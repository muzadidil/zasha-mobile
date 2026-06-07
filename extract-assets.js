const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const htmlPath = './order-bidding-zasha-standalone.html';
const html = fs.readFileSync(htmlPath, 'utf-8');

const manifestMatch = html.match(/<script type="__bundler\/manifest">([\s\S]*?)<\/script>/);
if (!manifestMatch) {
  console.error('❌ Manifest not found');
  process.exit(1);
}

const manifest = JSON.parse(manifestMatch[1]);
const resourceDir = './resources/js/order-bidding';

if (!fs.existsSync(resourceDir)) {
  fs.mkdirSync(resourceDir, { recursive: true });
}

const mimeMap = {
  'text/javascript': 'js',
  'application/javascript': 'js',
  'text/jsx': 'jsx',
  'text/css': 'css',
  'font/woff2': 'woff2',
  'font/woff': 'woff',
  'image/svg+xml': 'svg',
  'image/png': 'png',
  'image/jpeg': 'jpg',
};

console.log(`📦 Found ${Object.keys(manifest).length} assets\n`);

let results = [];

Object.entries(manifest).forEach(([uuid, entry]) => {
  try {
    const binaryStr = Buffer.from(entry.data, 'base64').toString('binary');
    let buffer = Buffer.from(binaryStr, 'binary');

    if (entry.compressed) {
      buffer = zlib.gunzipSync(buffer);
    }

    const ext = mimeMap[entry.mime] || 'bin';
    const shortUuid = uuid.slice(0, 8);
    const filename = `${shortUuid}.${ext}`;
    const filepath = path.join(resourceDir, filename);
    fs.writeFileSync(filepath, buffer);

    const sizeKb = (buffer.length / 1024).toFixed(1);
    results.push({ filename, sizeKb, mime: entry.mime, uuid });

    console.log(`✅ ${filename.padEnd(18)} ${sizeKb.padStart(8)} KB`);
  } catch (err) {
    console.error(`❌ ${uuid}: ${err.message}`);
  }
});

console.log(`\n📂 Extracted to: ${resourceDir}\n`);
console.log('Asset manifest:');
results.forEach(r => console.log(`  "${r.uuid}": "${r.filename}" (${r.sizeKb} KB)`));
