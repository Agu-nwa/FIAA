#!/usr/bin/env sh
set -eu

: "${SOURCE_DATABASE_URL:?Set SOURCE_DATABASE_URL to the PostgreSQL database to verify}"

FIAA_RESTORE_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fiaa-restore-drill.XXXXXX")
FIAA_RESTORE_DATA_DIR="$FIAA_RESTORE_DIR/data"
FIAA_RESTORE_PORT=${FIAA_RESTORE_PORT:-55433}
FIAA_RESTORE_USER=$(id -un)
FIAA_RESTORE_DB=fiaa_restore_drill
FIAA_RESTORE_URL="host=$FIAA_RESTORE_DIR port=$FIAA_RESTORE_PORT dbname=$FIAA_RESTORE_DB user=$FIAA_RESTORE_USER"
FIAA_EXPECTED_SCHEMA_VERSION=${FIAA_EXPECTED_SCHEMA_VERSION:-21}

cleanup() {
  case "$FIAA_RESTORE_DIR" in
    "${TMPDIR:-/tmp}"/fiaa-restore-drill.*) ;;
    *) echo "Refusing cleanup outside the restore-drill directory." >&2; exit 1 ;;
  esac
  if test -f "$FIAA_RESTORE_DATA_DIR/postmaster.pid"; then
    pg_ctl -D "$FIAA_RESTORE_DATA_DIR" -m fast stop >/dev/null 2>&1 || true
  fi
  find "$FIAA_RESTORE_DIR" -depth -delete
}
trap cleanup EXIT INT TERM

for command in pg_dump pg_restore initdb pg_ctl createdb psql; do
  command -v "$command" >/dev/null 2>&1 || { echo "$command is required for the restore drill." >&2; exit 1; }
done

umask 077
pg_dump "$SOURCE_DATABASE_URL" --format=custom --no-owner --no-acl --file="$FIAA_RESTORE_DIR/source.dump"
test -s "$FIAA_RESTORE_DIR/source.dump" || { echo "Backup artifact is empty." >&2; exit 1; }

initdb -D "$FIAA_RESTORE_DATA_DIR" --auth=trust --no-locale --encoding=UTF8 >/dev/null
pg_ctl -D "$FIAA_RESTORE_DATA_DIR" -l "$FIAA_RESTORE_DIR/postgres.log" -o "-F -k '$FIAA_RESTORE_DIR' -p $FIAA_RESTORE_PORT -c listen_addresses=''" start >/dev/null
createdb -h "$FIAA_RESTORE_DIR" -p "$FIAA_RESTORE_PORT" -U "$FIAA_RESTORE_USER" "$FIAA_RESTORE_DB"
psql "$FIAA_RESTORE_URL" -v ON_ERROR_STOP=1 -c "create role fiaa_api nologin; create role fiaa_worker nologin; create role fiaa_admin nologin;" >/dev/null
pg_restore --dbname="$FIAA_RESTORE_URL" --no-owner --no-acl --exit-on-error "$FIAA_RESTORE_DIR/source.dump"

count_query="select json_build_object(
  'products',(select count(*) from products),
  'fitments',(select count(*) from product_fitments),
  'prices',(select count(*) from product_prices),
  'inventory',(select count(*) from inventory),
  'orders',(select count(*) from orders),
  'orderItems',(select count(*) from order_items),
  'contentPages',(select count(*) from content_pages),
  'auditEvents',(select count(*) from audit_log)
)::text;"
source_counts=$(psql "$SOURCE_DATABASE_URL" -v ON_ERROR_STOP=1 -Atc "$count_query")
restored_counts=$(psql "$FIAA_RESTORE_URL" -v ON_ERROR_STOP=1 -Atc "$count_query")
test "$source_counts" = "$restored_counts" || { echo "Restored critical table counts do not match the source." >&2; exit 1; }

readiness=$(psql "$FIAA_RESTORE_URL" -v ON_ERROR_STOP=1 -Atc "select application_readiness($FIAA_EXPECTED_SCHEMA_VERSION)->>'ready';")
test "$readiness" = "true" || { echo "Restored database does not match expected schema version $FIAA_EXPECTED_SCHEMA_VERSION." >&2; exit 1; }

echo "Backup restored into an isolated cluster; schema readiness and critical table counts match."
