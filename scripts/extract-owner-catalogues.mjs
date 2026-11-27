import { createHash } from "node:crypto";
import { readFile, writeFile, mkdir } from "node:fs/promises";
import { resolve } from "node:path";

const root = resolve(import.meta.dirname, "..");
const inputs = {
  pads: resolve(root, "tmp/pdfs/brake-pads-bbox.html"),
  shoes: resolve(root, "tmp/pdfs/brake-shoes-bbox.html"),
  padsPdf: "/Users/Charles/Documents/brake pads stock catalog -new.xlsx(发给客户目录表）.pdf",
  shoesPdf: "/Users/Charles/Documents/WIN WORLD BRAKE SHOES.pdf"
};
const output = resolve(root, "data/catalogue-source-records.json");

function decode(value) {
  return value.replace(/<[^>]+>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'")
    .replace(/&#(\d+);/g, (_, code) => String.fromCodePoint(Number(code))).trim();
}

function pagesFrom(html) {
  return [...html.matchAll(/<page\b[^>]*>([\s\S]*?)<\/page>/g)].map((match, index) => ({
    number: index + 1,
    words: [...match[1].matchAll(/<word xMin="([\d.]+)" yMin="([\d.]+)" xMax="([\d.]+)" yMax="([\d.]+)">([\s\S]*?)<\/word>/g)]
      .map(word => ({ x1: Number(word[1]), y1: Number(word[2]), x2: Number(word[3]), y2: Number(word[4]), text: decode(word[5]) }))
      .filter(word => word.text)
  }));
}

function wordsInBand(words, top, bottom, left = 0, right = Infinity) {
  return words.filter(word => (word.y1 + word.y2) / 2 >= top && (word.y1 + word.y2) / 2 < bottom && word.x1 >= left && word.x1 < right);
}

function lines(words, tolerance = 2.2) {
  const result = [];
  for (const word of [...words].sort((a, b) => a.y1 - b.y1 || a.x1 - b.x1)) {
    let line = result.find(item => Math.abs(item.y - word.y1) <= tolerance);
    if (!line) { line = { y: word.y1, words: [] }; result.push(line); }
    line.words.push(word);
  }
  return result.sort((a, b) => a.y - b.y).map(line => line.words.sort((a, b) => a.x1 - b.x1).map(word => word.text).join(" ").replace(/\s+/g, " ").trim()).filter(Boolean);
}

function boundsFor(anchors, index, pageHeight = 842) {
  const current = anchors[index].y;
  const previous = anchors[index - 1]?.y;
  const next = anchors[index + 1]?.y;
  const top = previous == null ? Math.max(0, current - Math.max(45, (next - current) / 2)) : (previous + current) / 2;
  const bottom = next == null ? Math.min(pageHeight, current + Math.max(45, (current - previous) / 2)) : (current + next) / 2;
  return [top, bottom];
}

function dimensionsFrom(text) {
  const match = text.replace(/[：]/g, ":").match(/(\d+(?:\.\d+)?)\s*[xX×]\s*(\d+(?:\.\d+)?)\s*[xX×]\s*(\d+(?:\.\d+)?)/);
  return match ? { widthMm: Number(match[1]), heightMm: Number(match[2]), thicknessMm: Number(match[3]), raw: match[0] } : null;
}

function shoeDimensionsFrom(text) {
  const normalized = text.replace(/[：]/g, ":");
  const values = {};
  for (const [key, pattern] of Object.entries({ shoeThicknessMm: /\bT\s*:\s*(\d+(?:\.\d+)?)/i, liningThicknessMm: /\bt\s*:\s*(\d+(?:\.\d+)?)/, widthMm: /\bW\s*:\s*(\d+(?:\.\d+)?)/i, radiusMm: /\bR\s*:\s*(\d+(?:\.\d+)?)/i })) {
    const match = normalized.match(pattern); if (match) values[key] = Number(match[1]);
  }
  return Object.keys(values).length ? { ...values, raw: normalized.trim() } : null;
}

function normalizedApplications(rawLines) {
  return rawLines.map(raw => {
    const separator = raw.match(/^([^»]+)\s*»\s*(.+)$/);
    if (separator) return { make: separator[1].trim(), model: separator[2].trim(), raw };
    const spaced = raw.match(/^([A-Z][A-Z0-9 .&-]{1,24})\s{2,}(.+)$/);
    return spaced ? { make: spaced[1].trim(), model: spaced[2].trim(), raw } : { raw };
  });
}

function extractPads(html) {
  const records = [];
  for (const page of pagesFrom(html)) {
    const anchors = page.words.filter(word => word.x1 < 105 && /^(?:D|RD)\d+(?:-\d+)?$/i.test(word.text))
      .map(word => ({ sku: word.text.toUpperCase(), y: (word.y1 + word.y2) / 2 })).sort((a, b) => a.y - b.y);
    anchors.forEach((anchor, index) => {
      const [top, bottom] = boundsFor(anchors, index);
      const band = wordsInBand(page.words, top, bottom);
      const oemReferences = [...new Set(band.filter(word => word.x1 >= 100 && word.x1 < 275)
        .map(word => word.text).filter(text => /\d/.test(text) && /^[A-Z0-9][A-Z0-9./-]{3,}$/i.test(text) && text.toUpperCase() !== anchor.sku))];
      const dimensionText = lines(band.filter(word => word.x1 >= 250 && word.x1 < 365)).join(" ");
      const dimensions = dimensionsFrom(dimensionText);
      const applicationLines = lines(band.filter(word => word.x1 >= 350)).filter(line => !/^(Car Application|Picture|Size)$/i.test(line));
      const warnings = [];
      if (!dimensions) warnings.push("dimensions-not-structured");
      if (!applicationLines.length) warnings.push("vehicle-application-missing");
      records.push({ kind: "brake_pad", sourcePage: page.number, sourceKey: anchor.sku, oemReferences, dimensions, applications: normalizedApplications(applicationLines), warnings });
    });
  }
  return records;
}

function extractShoes(html) {
  const records = [];
  for (const page of pagesFrom(html)) {
    const anchors = page.words.filter(word => word.x1 < 115 && /^\d{1,3}$/.test(word.text) && Number(word.text) >= 1 && Number(word.text) <= 450)
      .map(word => ({ item: Number(word.text), y: (word.y1 + word.y2) / 2 })).sort((a, b) => a.y - b.y)
      .filter((anchor, index, all) => index === 0 || anchor.item !== all[index - 1].item);
    if (page.number === 7 && !anchors.some(anchor => anchor.item === 32)) {
      const printedFmsi = page.words.find(word => word.text.toUpperCase() === "S523");
      if (printedFmsi) anchors.push({ item: null, sourceKey: "SHOE-P007-S523", y: (printedFmsi.y1 + printedFmsi.y2) / 2 });
      anchors.sort((a, b) => a.y - b.y);
    }
    anchors.forEach((anchor, index) => {
      const [top, bottom] = boundsFor(anchors, index);
      const band = wordsInBand(page.words, top, bottom);
      const dimensionText = lines(band.filter(word => word.x1 >= 65 && word.x1 < 275)).filter(line => /[TtWR]\s*[:：]/.test(line)).join(" ");
      const dimensions = shoeDimensionsFrom(dimensionText);
      const applicationLines = lines(band.filter(word => word.x1 >= 250 && word.x1 < 445)).filter(line => !/^(VEHICLE|FMSI SERIES|OTHER SERIES)$/i.test(line));
      const manufacturerNumbers = [...new Set(lines(band.filter(word => word.x1 >= 430 && word.x1 < 510)).filter(line => !/^NO\.?$/i.test(line)))];
      const fmsi = [...new Set(lines(band.filter(word => word.x1 >= 495)).flatMap(line => line.match(/\bS\d{2,4}\b/gi) || []).map(value => value.toUpperCase()))];
      const warnings = [];
      if (anchor.item == null) warnings.push("item-number-not-printed");
      if (!dimensions) warnings.push("dimensions-missing");
      if (!applicationLines.length) warnings.push("vehicle-application-missing");
      if (!fmsi.length && !manufacturerNumbers.length) warnings.push("search-reference-missing");
      records.push({ kind: "brake_shoe", sourcePage: page.number, sourceKey: anchor.sourceKey || `SHOE-${String(anchor.item).padStart(3, "0")}`, itemNumber: anchor.item, manufacturerNumbers, fmsi, dimensions, applications: normalizedApplications(applicationLines), warnings });
    });
  }
  return records;
}

function mergePadRecords(records) {
  const grouped = new Map();
  for (const record of records) {
    const current = grouped.get(record.sourceKey);
    if (!current) {
      grouped.set(record.sourceKey, { ...record, sourcePages: [record.sourcePage], pageEvidence: [{ page: record.sourcePage, oemReferences: record.oemReferences, dimensions: record.dimensions, applications: record.applications }], warnings: [...record.warnings] });
      continue;
    }
    current.sourcePages.push(record.sourcePage);
    current.pageEvidence.push({ page: record.sourcePage, oemReferences: record.oemReferences, dimensions: record.dimensions, applications: record.applications });
    current.oemReferences = [...new Set([...current.oemReferences, ...record.oemReferences])];
    const seenApplications = new Set(current.applications.map(item => JSON.stringify(item)));
    for (const application of record.applications) if (!seenApplications.has(JSON.stringify(application))) current.applications.push(application);
    if (record.dimensions && current.dimensions && JSON.stringify(record.dimensions) !== JSON.stringify(current.dimensions)) current.warnings.push("conflicting-dimensions-across-pages");
    if (!current.dimensions && record.dimensions) current.dimensions = record.dimensions;
    current.warnings = [...new Set([...current.warnings, ...record.warnings])];
  }
  return [...grouped.values()].map(record => ({ ...record, sourcePages: [...new Set(record.sourcePages)].sort((a, b) => a - b) }));
}

const [padsHtml, shoesHtml, padsPdf, shoesPdf] = await Promise.all([readFile(inputs.pads, "utf8"), readFile(inputs.shoes, "utf8"), readFile(inputs.padsPdf), readFile(inputs.shoesPdf)]);
const catalogues = [
  { code: "owner-brake-pads-2026", title: "Owner Brake Pads Stock Catalogue", originalFilename: "brake pads stock catalog -new.xlsx(发给客户目录表）.pdf", productKind: "brake_pad", pageCount: 216, sha256: createHash("sha256").update(padsPdf).digest("hex") },
  { code: "owner-brake-shoes-2026", title: "WIN WORLD Brake Shoes Catalogue", originalFilename: "WIN WORLD BRAKE SHOES.pdf", productKind: "brake_shoe", pageCount: 90, sha256: createHash("sha256").update(shoesPdf).digest("hex") }
];
const records = [...mergePadRecords(extractPads(padsHtml)).map(record => ({ catalogueCode: catalogues[0].code, ...record })), ...extractShoes(shoesHtml).map(record => ({ catalogueCode: catalogues[1].code, sourcePages: [record.sourcePage], ...record }))];
const duplicateKeys = records.map(record => `${record.catalogueCode}:${record.sourceKey}`).filter((key, index, all) => all.indexOf(key) !== index);
if (duplicateKeys.length) throw new Error(`Duplicate source keys: ${[...new Set(duplicateKeys)].join(", ")}`);
await mkdir(resolve(root, "data"), { recursive: true });
await writeFile(output, `${JSON.stringify({ schemaVersion: 1, generatedAt: new Date().toISOString(), catalogues, records }, null, 2)}\n`);
const summary = records.reduce((result, record) => { result[record.kind] = (result[record.kind] || 0) + 1; result.warnings += record.warnings.length; return result; }, { warnings: 0 });
console.log(JSON.stringify({ output, records: records.length, ...summary }, null, 2));
