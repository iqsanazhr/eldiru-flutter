#!/usr/bin/env node
/**
 * AGY CLI Remote Cloud Bridge for EldiruKu Flutter (Android & iOS).
 * Supports Bearer Token authentication, --remote-agent cloud execution,
 * live NDJSON streaming (--output-format stream-json), and Cloudflare Tunnel / LAN access.
 */
import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { spawn } from 'node:child_process';

const HOST = process.env.AGY_BRIDGE_HOST || '127.0.0.1';
const PORT = Number(process.env.AGY_BRIDGE_PORT || 48321);
const AGY_BIN = process.env.AGY_BIN || 'agy';
const AUTH_TOKEN = process.env.AGY_BRIDGE_TOKEN || crypto.randomBytes(18).toString('base64url');
const MAX_BODY_BYTES = 32 * 1024 * 1024;

let modelsCache = { fetchedAt: 0, models: [] };

function checkAuth(req) {
  if (!AUTH_TOKEN) return true;
  const header = String(req.headers.authorization || '').trim();
  return header === `Bearer ${AUTH_TOKEN}`;
}

function corsHeaders() {
  return {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Cache-Control': 'no-store'
  };
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    ...corsHeaders()
  });
  res.end(body);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (c) => {
      total += c.length;
      if (total > MAX_BODY_BYTES) {
        reject(new Error('Payload terlalu besar (maks. 32 MB).'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        resolve(raw.trim() ? JSON.parse(raw) : {});
      } catch (e) {
        reject(new Error(`Body JSON tidak valid: ${e.message}`));
      }
    });
    req.on('error', reject);
  });
}

function parseModelsStdout(raw) {
  const out = [];
  for (const line of String(raw || '').split(/\r?\n/)) {
    const t = line.trim();
    if (!t || /^fetching/i.test(t)) continue;
    const parts = t.split(/\t+|\s{2,}/);
    const id = (parts[0] || '').trim();
    if (!id || id.includes(' ')) continue;
    const name = (parts[1] || id).trim();
    out.push({ id, name });
  }
  return out;
}

function spawnSimple(args, timeoutMs = 45000) {
  return new Promise((resolve, reject) => {
    const child = spawn(AGY_BIN, args, { stdio: ['ignore', 'pipe', 'pipe'], windowsHide: true });
    let stdout = '';
    let stderr = '';
    const timer = setTimeout(() => {
      try { child.kill('SIGTERM'); } catch (_) {}
      reject(new Error('Perintah agy melewati batas waktu.'));
    }, timeoutMs);
    child.stdout.on('data', (c) => (stdout += c.toString('utf8')));
    child.stderr.on('data', (c) => (stderr += c.toString('utf8')));
    child.on('error', (e) => { clearTimeout(timer); reject(e); });
    child.on('close', (code) => {
      clearTimeout(timer);
      if (code !== 0) reject(new Error(stderr.trim() || `agy exited ${code}`));
      else resolve({ stdout, stderr });
    });
  });
}

function stageAttachments(attachments) {
  if (!Array.isArray(attachments) || attachments.length === 0) return { tempDir: null, paths: [] };
  const valid = attachments.filter((a) => a && typeof a.base64Data === 'string' && a.base64Data.trim());
  if (valid.length === 0) return { tempDir: null, paths: [] };
  const tempDir = fs.mkdtempSync(path.join(os.tmpdir(), 'eldiru-cloud-'));
  const paths = [];
  valid.forEach((a, i) => {
    const safe = path.basename(String(a.name || `materi_${i + 1}.bin`)).replace(/[^a-zA-Z0-9._-]+/g, '_');
    const full = path.join(tempDir, `${i + 1}_${safe}`);
    const clean = a.base64Data.replace(/^data:[^;]+;base64,/, '').replace(/\s+/g, '');
    fs.writeFileSync(full, Buffer.from(clean, 'base64'));
    paths.push(full);
  });
  return { tempDir, paths };
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, corsHeaders());
    res.end();
    return;
  }

  if (!checkAuth(req)) {
    sendJson(res, 401, { ok: false, error: 'Unauthorized: Bearer token tidak cocok.' });
    return;
  }

  const reqUrl = new URL(req.url || '/', `http://${HOST}:${PORT}`);

  if (req.method === 'GET' && reqUrl.pathname === '/health') {
    try {
      await spawnSimple(['--help'], 8000);
      sendJson(res, 200, { ok: true, service: 'eldiru-agy-cloud-bridge', version: '1.1.0', streaming: true });
    } catch (e) {
      sendJson(res, 500, { ok: false, error: e.message });
    }
    return;
  }

  if (req.method === 'GET' && reqUrl.pathname === '/models') {
    try {
      const refresh = reqUrl.searchParams.get('refresh') === '1';
      if (!refresh && modelsCache.models.length > 0 && Date.now() - modelsCache.fetchedAt < 60000) {
        sendJson(res, 200, { ok: true, models: modelsCache.models });
        return;
      }
      const { stdout } = await spawnSimple(['models'], 45000);
      const models = parseModelsStdout(stdout);
      modelsCache = { fetchedAt: Date.now(), models };
      sendJson(res, 200, { ok: true, models });
    } catch (e) {
      sendJson(res, 500, { ok: false, error: e.message });
    }
    return;
  }

  if (req.method === 'POST' && reqUrl.pathname === '/solve') {
    let stagedTempDir = null;
    try {
      const body = await readJsonBody(req);
      let prompt = String(body?.prompt || '').trim();
      if (!prompt) {
        sendJson(res, 400, { ok: false, error: 'Prompt kosong.' });
        return;
      }

      const model = String(body?.model || '').trim();
      const timeoutSec = Math.min(600, Math.max(30, Number(body?.timeoutSec) || 240));
      const useRemoteAgent = Boolean(body?.remoteAgent);

      const args = [
        '--disable-slash-commands',
        '--output-format',
        'stream-json',
        '--print-timeout',
        `${timeoutSec}s`
      ];
      if (useRemoteAgent) args.push('--remote-agent');
      if (model) args.push('--model', model);

      const { tempDir, paths } = stageAttachments(body?.attachments);
      stagedTempDir = tempDir;
      if (tempDir && paths.length > 0) {
        args.push('--add-dir', tempDir);
        prompt = `BACA FILE MATERI REFERENSI BERIKUT:\n${paths.map((p) => `- ${p}`).join('\n')}\n\n${prompt}`;
      }

      res.writeHead(200, {
        'Content-Type': 'application/x-ndjson; charset=utf-8',
        'Transfer-Encoding': 'chunked',
        Connection: 'keep-alive',
        ...corsHeaders()
      });

      const emit = (obj) => {
        if (!res.writableEnded) {
          try { res.write(`${JSON.stringify(obj)}\n`); } catch (_) {}
        }
      };

      const startedAt = Date.now();
      const elapsed = () => Number(((Date.now() - startedAt) / 1000).toFixed(1));

      await new Promise((resolve) => {
        const child = spawn(AGY_BIN, args, { stdio: ['pipe', 'pipe', 'pipe'], windowsHide: true });
        const pid = child.pid || null;
        let lineBuf = '';
        let finalResult = null;
        let streamedText = '';
        let conversationId = '';
        let statusText = `AGY Cloud aktif (PID ${pid}) — menghubungkan sesi...`;

        emit({
          type: 'progress',
          pid,
          elapsedSeconds: elapsed(),
          statusText,
          log: `AGY Cloud aktif (PID ${pid}${useRemoteAgent ? ', --remote-agent' : ''})`
        });

        const hb = setInterval(() => {
          emit({ type: 'heartbeat', pid, conversationId, elapsedSeconds: elapsed(), statusText });
        }, 1000);

        const done = (errMsg, text) => {
          clearInterval(hb);
          if (errMsg) emit({ type: 'error', ok: false, error: errMsg });
          else emit({ type: 'done', ok: true, text, model: model || 'default', conversationId, pid, durationSeconds: elapsed() });
          if (!res.writableEnded) res.end();
          resolve();
        };

        res.on('close', () => {
          if (!res.writableEnded) {
            try { child.kill('SIGTERM'); } catch (_) {}
            clearInterval(hb);
            resolve();
          }
        });

        const handleLine = (line) => {
          const t = line.trim();
          if (!t) return;
          let ev;
          try { ev = JSON.parse(t); } catch (_) { return; }
          const kind = String(ev.event || ev.type || '').toLowerCase();
          if (ev.conversation_id && !conversationId) conversationId = String(ev.conversation_id);
          if (kind === 'init') {
            statusText = 'Sesi AGY terhubung — model sedang menganalisis soal...';
            emit({
              type: 'progress',
              pid,
              conversationId,
              elapsedSeconds: elapsed(),
              statusText,
              log: `Sesi aktif #${conversationId.slice(0, 8)} (${model || 'default'})`
            });
          } else if (kind === 'result' && ev.result) {
            finalResult = ev.result;
          } else {
            const delta = (typeof ev.delta === 'string' ? ev.delta : ev.delta?.text) ||
              (typeof ev.text === 'string' ? ev.text : '') || '';
            if (delta) {
              streamedText += delta;
              statusText = `AGY menulis jawaban JSON (${streamedText.length} kar)...`;
              emit({ type: 'progress', pid, conversationId, elapsedSeconds: elapsed(), statusText });
            }
          }
        };

        child.stdout.on('data', (chunk) => {
          lineBuf += chunk.toString('utf8');
          let nl = lineBuf.indexOf('\n');
          while (nl !== -1) {
            handleLine(lineBuf.slice(0, nl));
            lineBuf = lineBuf.slice(nl + 1);
            nl = lineBuf.indexOf('\n');
          }
        });

        child.on('error', (e) => done(e.message, ''));
        child.on('close', (code) => {
          if (lineBuf.trim()) handleLine(lineBuf);
          const text = String(finalResult?.response || streamedText || '').trim();
          if (finalResult?.status === 'ERROR') {
            done(finalResult.error || `AGY gagal (kode ${code})`, '');
          } else if (!text) {
            done(`AGY selesai tanpa jawaban (kode ${code}).`, '');
          } else {
            done(null, text);
          }
        });

        child.stdin.write(prompt, 'utf8');
        child.stdin.end();
      });
    } catch (e) {
      if (!res.writableEnded) sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      if (stagedTempDir) fs.rmSync(stagedTempDir, { recursive: true, force: true });
    }
    return;
  }

  sendJson(res, 404, { ok: false, error: 'Endpoint tidak ditemukan.' });
});

server.listen(PORT, HOST, () => {
  console.log('==============================================================');
  console.log(`[EldiruKu AGY Cloud Bridge] Aktif di http://${HOST}:${PORT}`);
  console.log(`[EldiruKu AGY Cloud Bridge] Bearer Token : ${AUTH_TOKEN}`);
  console.log('[EldiruKu AGY Cloud Bridge] Untuk akses dari HP via Internet:');
  console.log(`  cloudflared tunnel --url http://${HOST}:${PORT}`);
  console.log('==============================================================');
});
