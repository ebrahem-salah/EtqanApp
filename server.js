const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');

const PORT = 8080;
const HOST = '127.0.0.1';
const PUBLIC_DIR = path.resolve(__dirname, 'build', 'web');
const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.mp4': 'video/mp4',
  '.json': 'application/json; charset=utf-8',
  '.ttf': 'font/ttf'
};

function requestHandler(req, res) {
  // CORS Preflight
  if (req.method === 'OPTIONS') {
    res.writeHead(200, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization, Accept, X-Requested-With'
    });
    res.end();
    return;
  }

  // Live Backend Proxy Route: /api/v1/* -> https://etqan.ebnywep.com/api/v1/*
  if (req.url.startsWith('/api/v1/')) {
    const backendPath = req.url;
    const targetUrl = 'https://etqan.ebnywep.com' + backendPath;

    const proxyHeaders = {
      'Accept': req.headers['accept'] || 'application/json',
      'Content-Type': req.headers['content-type'] || 'application/json',
      'User-Agent': 'EtqanMobileApp/2.0'
    };
    if (req.headers['authorization']) {
      proxyHeaders['Authorization'] = req.headers['authorization'];
    }

    const proxyReq = https.request(targetUrl, {
      method: req.method,
      headers: proxyHeaders
    }, (proxyRes) => {
      res.writeHead(proxyRes.statusCode, {
        'Content-Type': proxyRes.headers['content-type'] || 'application/json; charset=utf-8',
        'Access-Control-Allow-Origin': '*'
      });
      proxyRes.pipe(res);
    });

    proxyReq.on('error', (err) => {
      console.warn('Proxy error for', targetUrl, ':', err.message);
      // Fallback to local real data dump if available
      const cleanName = backendPath.replace('/api/v1/', '').split('?')[0].split('/')[0];
      const fallbackFile = path.join(__dirname, 'assets', 'data', cleanName + '.json');
      if (fs.existsSync(fallbackFile)) {
        res.writeHead(200, {
          'Content-Type': 'application/json; charset=utf-8',
          'Access-Control-Allow-Origin': '*'
        });
        fs.createReadStream(fallbackFile).pipe(res);
      } else {
        res.writeHead(502, {
          'Content-Type': 'application/json; charset=utf-8',
          'Access-Control-Allow-Origin': '*'
        });
        res.end(JSON.stringify({ error: 'Backend unreachable', details: err.message }));
      }
    });

    req.pipe(proxyReq);
    return;
  }

  // Static File Serving (strictly scoped to PUBLIC_DIR, no dotfiles, no traversal)
  let reqPath = req.url.split('?')[0];
  try {
    reqPath = decodeURIComponent(reqPath);
  } catch (_) {
    res.writeHead(400, {'Content-Type': 'text/plain; charset=utf-8'});
    res.end('400 Bad Request');
    return;
  }
  if (reqPath === '/' || reqPath === '') reqPath = '/index.html';
  const normalized = path.posix.normalize('/' + reqPath);
  if (normalized.split('/').some((seg) => seg.startsWith('.'))) {
    res.writeHead(403, {'Content-Type': 'text/plain; charset=utf-8'});
    res.end('403 Forbidden');
    return;
  }
  const filePath = path.resolve(PUBLIC_DIR, '.' + normalized);
  if (!filePath.startsWith(PUBLIC_DIR + path.sep)) {
    res.writeHead(403, {'Content-Type': 'text/plain; charset=utf-8'});
    res.end('403 Forbidden');
    return;
  }

  fs.stat(filePath, (err, stats) => {
    if (err || !stats.isFile()) {
      res.writeHead(404, {'Content-Type': 'text/plain; charset=utf-8'});
      res.end('404 Not Found: ' + reqPath);
      return;
    }
    const ext = path.extname(filePath).toLowerCase();
    const contentType = MIME[ext] || 'application/octet-stream';
    res.writeHead(200, {
      'Content-Type': contentType,
      'Access-Control-Allow-Origin': '*'
    });
    fs.createReadStream(filePath).pipe(res);
  });
}

// Local-only development server on 127.0.0.1:8080
const server = http.createServer(requestHandler);
server.listen(PORT, HOST, () => {
  console.log(`Etqan Local Dev Server running at http://${HOST}:${PORT}/`);
});
