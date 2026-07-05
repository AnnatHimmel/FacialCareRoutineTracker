const express = require('express');
const cors = require('cors');
const path = require('path');
const fs = require('fs');
const { scrapeUrl } = require('./scrapers/index');

const app = express();
const PORT = 3001;
// Loopback only — this server can overwrite the bundled app assets, so it
// must never be reachable from the network.
const HOST = '127.0.0.1';
const MASTER_PRODUCTS_PATH = path.join(__dirname, '..', 'assets', 'data', 'master_products.json');
const INCOMPATIBILITY_RULES_PATH = path.join(__dirname, '..', 'assets', 'data', 'incompatibility_rules.json');

// Same-origin only: the portal UI is served by this server itself. A wildcard
// here would let any page in the admin's browser rewrite master data.
app.use(cors({
  origin: [`http://localhost:${PORT}`, `http://${HOST}:${PORT}`],
}));
app.use(express.json({ limit: '10mb' }));
app.use(express.static(path.join(__dirname, 'public')));
app.use('/assets', express.static(path.join(__dirname, '..', 'assets')));

// Returns an error string, or null when the payload may be written to disk.
function validateMasterPayload(body) {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    return 'payload must be a JSON object';
  }
  if (!Array.isArray(body.categories)) return 'categories must be an array';
  if (!Array.isArray(body.products)) return 'products must be an array';
  return null;
}

function validateRulesPayload(body) {
  if (body === null || typeof body !== 'object' || Array.isArray(body)) {
    return 'payload must be a JSON object';
  }
  if (!Array.isArray(body.rules)) return 'rules must be an array';
  return null;
}

app.post('/api/scrape', async (req, res, next) => {
  try {
    const { urls } = req.body;
    if (!Array.isArray(urls)) {
      return res.status(400).json({ error: 'urls must be an array' });
    }
    const results = await Promise.all(urls.map(scrapeUrl));
    res.json({ results });
  } catch (err) {
    // Express 4 does not forward rejected async handlers on its own.
    next(err);
  }
});

app.get('/api/master-products', (req, res) => {
  try {
    const data = fs.readFileSync(MASTER_PRODUCTS_PATH, 'utf8');
    res.json(JSON.parse(data));
  } catch (err) {
    res.json({ categories: [], products: [] });
  }
});

function formatMasterProducts(data) {
  const entries = Object.entries(data);
  const parts = [];
  entries.forEach(([key, value], i) => {
    const comma = i < entries.length - 1 ? ',' : '';
    if (key === 'categories' && Array.isArray(value)) {
      const lines = ['  ' + JSON.stringify(key) + ': ['];
      value.forEach((cat, j) => {
        lines.push('    ' + JSON.stringify(cat) + (j < value.length - 1 ? ',' : ''));
      });
      lines.push('  ]' + comma);
      parts.push(lines.join('\n'));
    } else {
      const valueStr = JSON.stringify(value, null, 2)
        .split('\n')
        .map((line, idx) => idx === 0 ? line : '  ' + line)
        .join('\n');
      parts.push('  ' + JSON.stringify(key) + ': ' + valueStr + comma);
    }
  });
  return '{\n' + parts.join('\n') + '\n}\n';
}

app.post('/api/export', (req, res) => {
  const invalid = validateMasterPayload(req.body);
  if (invalid) {
    return res.status(400).json({ error: invalid });
  }
  try {
    fs.writeFileSync(MASTER_PRODUCTS_PATH, formatMasterProducts(req.body), 'utf8');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/incompatibility-rules', (req, res) => {
  try {
    const data = fs.readFileSync(INCOMPATIBILITY_RULES_PATH, 'utf8');
    res.json(JSON.parse(data));
  } catch {
    res.json({ rules: [] });
  }
});

app.post('/api/export-rules', (req, res) => {
  const invalid = validateRulesPayload(req.body);
  if (invalid) {
    return res.status(400).json({ error: invalid });
  }
  try {
    fs.writeFileSync(INCOMPATIBILITY_RULES_PATH, JSON.stringify(req.body, null, 2), 'utf8');
    res.json({ ok: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// Listen only when run directly (`node server.js`); tests require() the app.
if (require.main === module) {
  app.listen(PORT, HOST, () => {
    console.log(`Admin portal running at http://${HOST}:${PORT}`);
  });
}

module.exports = {
  app,
  HOST,
  PORT,
  validateMasterPayload,
  validateRulesPayload,
  formatMasterProducts,
};
