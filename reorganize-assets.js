const fs = require('fs');
const path = require('path');

const sourceDir = './resources/js/order-bidding';
const targetBase = './order-bidding-assets';

// Asset classification
const assets = {
  js: [
    '5dddc5eb.js',   // vendor bundle 1
    '163e4b3c.js',   // vendor bundle 2
    '233d604d.js',   // main app bundle (largest)
    '207df994.jsx',
    '5237c012.js',
    'd18d2683.jsx',
    '5b4aebf8.js'    // entry/bootstrap
  ],
  fonts: [
    '62abffc7.woff2',
    'f14da348.woff2',
    '896c06f9.woff2',
    '555bd118.woff2'
  ]
};

// Move files
for (const [category, files] of Object.entries(assets)) {
  files.forEach(filename => {
    const src = path.join(sourceDir, filename);
    const dest = path.join(targetBase, category, filename);
    
    if (fs.existsSync(src)) {
      fs.copyFileSync(src, dest);
      console.log(`✅ ${category}/${filename}`);
    } else {
      console.log(`❌ NOT FOUND: ${filename}`);
    }
  });
}

console.log('\n📦 Assets organized:');
console.log('  js/     — 7 JavaScript chunks');
console.log('  fonts/  — 4 WOFF2 font files');
