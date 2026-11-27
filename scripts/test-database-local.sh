#!/usr/bin/env sh
set -eu

FIAA_TEST_PG_DIR=$(mktemp -d "${TMPDIR:-/tmp}/fiaa-postgres.XXXXXX")
FIAA_TEST_PG_PORT=${FIAA_TEST_PG_PORT:-55432}
FIAA_TEST_PG_USER=$(id -un)

cleanup() {
  if test -f "$FIAA_TEST_PG_DIR/postmaster.pid"; then
    pg_ctl -D "$FIAA_TEST_PG_DIR" -m fast stop >/dev/null 2>&1 || true
  fi
  find "$FIAA_TEST_PG_DIR" -depth -delete
}
trap cleanup EXIT INT TERM

if pg_isready -h "$FIAA_TEST_PG_DIR" -p "$FIAA_TEST_PG_PORT" -q; then
  echo "Refusing to use an occupied temporary PostgreSQL socket/port." >&2
  exit 1
fi

initdb -D "$FIAA_TEST_PG_DIR" --auth=trust --no-locale --encoding=UTF8 >/dev/null
pg_ctl -D "$FIAA_TEST_PG_DIR" -l "$FIAA_TEST_PG_DIR/postgres.log" -o "-F -k '$FIAA_TEST_PG_DIR' -p $FIAA_TEST_PG_PORT" start >/dev/null
createdb -h "$FIAA_TEST_PG_DIR" -p "$FIAA_TEST_PG_PORT" -U "$FIAA_TEST_PG_USER" fiaa_test

DATABASE_URL="host=$FIAA_TEST_PG_DIR port=$FIAA_TEST_PG_PORT dbname=fiaa_test user=$FIAA_TEST_PG_USER" \
  sh scripts/test-database.sh

DATABASE_URL="host=$FIAA_TEST_PG_DIR port=$FIAA_TEST_PG_PORT dbname=fiaa_test user=$FIAA_TEST_PG_USER" \
CATALOGUE_APPROVED_BY="Automated catalogue import test" \
OWNER_APPROVED_CATALOGUE_IMPORT=true \
  node scripts/import-owner-catalogues.mjs

FIAA_TEST_DSN="host=$FIAA_TEST_PG_DIR port=$FIAA_TEST_PG_PORT dbname=fiaa_test user=$FIAA_TEST_PG_USER"
test "$(psql "$FIAA_TEST_DSN" -Atc 'select count(*) from catalogue_reference_records')" = "1840"
test "$(psql "$FIAA_TEST_DSN" -Atc "select source_key from search_catalogue_references('04465-02240',null,null,'brake_pad',1,0)")" = "D1210-8330"
test "$(psql "$FIAA_TEST_DSN" -Atc "select source_key from search_catalogue_references('S945',null,null,'brake_shoe',1,0)")" = "SHOE-221"
test "$(psql "$FIAA_TEST_DSN" -Atc "select source_key from search_catalogue_references('S523',null,null,'brake_shoe',1,0)")" = "SHOE-P007-S523"

SOURCE_DATABASE_URL="host=$FIAA_TEST_PG_DIR port=$FIAA_TEST_PG_PORT dbname=fiaa_test user=$FIAA_TEST_PG_USER" \
  sh scripts/verify-backup-restore.sh
