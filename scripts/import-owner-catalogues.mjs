import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import pg from "pg";

const { Client } = pg;
const databaseUrl = process.env.DATABASE_URL;
const approvedBy = process.env.CATALOGUE_APPROVED_BY?.trim();
if (!databaseUrl) throw new Error("DATABASE_URL is required");
if (process.env.OWNER_APPROVED_CATALOGUE_IMPORT !== "true" || !approvedBy) {
  throw new Error("Set OWNER_APPROVED_CATALOGUE_IMPORT=true and CATALOGUE_APPROVED_BY to record explicit owner approval");
}

const payload = JSON.parse(await readFile(new URL("../data/catalogue-source-records.json", import.meta.url), "utf8"));
if (payload.schemaVersion !== 1 || !Array.isArray(payload.catalogues) || !Array.isArray(payload.records)) throw new Error("Unsupported catalogue extraction payload");
function databaseConfig(value) {
  if (value.includes("://")) return { connectionString: value };
  const entries = [...value.matchAll(/([a-z_]+)=(?:'([^']*)'|(\S+))/gi)].map(match => [match[1], match[2] ?? match[3]]);
  const parsed = Object.fromEntries(entries);
  return { host: parsed.host, port: parsed.port ? Number(parsed.port) : undefined, database: parsed.dbname, user: parsed.user, password: parsed.password };
}

const client = new Client(databaseConfig(databaseUrl));
await client.connect();
try {
  await client.query("begin");
  const catalogueIds = new Map();
  for (const source of payload.catalogues) {
    const result = await client.query(
      `insert into catalogue_sources(code,title,product_kind,original_filename,file_sha256,page_count,owner_approved_at,owner_approved_by)
       values($1,$2,$3,$4,$5,$6,now(),$7)
       on conflict(code) do update set title=excluded.title,product_kind=excluded.product_kind,original_filename=excluded.original_filename,
         file_sha256=excluded.file_sha256,page_count=excluded.page_count,owner_approved_at=excluded.owner_approved_at,
         owner_approved_by=excluded.owner_approved_by,updated_at=now()
       returning id`,
      [source.code, source.title, source.productKind, source.originalFilename, source.sha256, source.pageCount, approvedBy]
    );
    catalogueIds.set(source.code, result.rows[0].id);
  }
  for (const record of payload.records) {
    const catalogueId = catalogueIds.get(record.catalogueCode);
    if (!catalogueId) throw new Error(`Unknown catalogue ${record.catalogueCode}`);
    const recordHash = createHash("sha256").update(JSON.stringify(record)).digest("hex");
    const searchableText = [record.sourceKey, ...(record.oemReferences || []), ...(record.manufacturerNumbers || []), ...(record.fmsi || []), ...(record.applications || []).flatMap(item => [item.make, item.model, item.raw])].filter(Boolean).join(" ");
    await client.query(
      `insert into catalogue_reference_records(catalogue_id,source_key,product_kind,source_pages,oem_references,manufacturer_numbers,fmsi_references,
         dimensions,applications,extraction_warnings,page_evidence,record_sha256,searchable_text)
       values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13)
       on conflict(catalogue_id,source_key) do update set product_kind=excluded.product_kind,source_pages=excluded.source_pages,
         oem_references=excluded.oem_references,manufacturer_numbers=excluded.manufacturer_numbers,fmsi_references=excluded.fmsi_references,
         dimensions=excluded.dimensions,applications=excluded.applications,extraction_warnings=excluded.extraction_warnings,
         page_evidence=excluded.page_evidence,record_sha256=excluded.record_sha256,searchable_text=excluded.searchable_text,updated_at=now()`,
      [catalogueId, record.sourceKey, record.kind, record.sourcePages, record.oemReferences || [], record.manufacturerNumbers || [], record.fmsi || [],
        record.dimensions || null, JSON.stringify(record.applications || []), record.warnings || [], JSON.stringify(record.pageEvidence || []), recordHash, searchableText]
    );
  }
  await client.query("commit");
  console.log(`Imported ${payload.records.length} owner-approved catalogue references from ${payload.catalogues.length} catalogues.`);
} catch (error) {
  await client.query("rollback");
  throw error;
} finally {
  await client.end();
}
