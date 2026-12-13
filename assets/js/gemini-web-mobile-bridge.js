/**
 * Mobile Gemini Web Bridge for Flutter InAppWebView (Android & iOS).
 * Communicates progress, completion, and errors back to Dart via
 * window.flutter_inappwebview.callHandler(...).
 */
(function () {
  'use strict';

  if (window.__ELDIRU_MOBILE_GEMINI_BRIDGE__) {
    return;
  }
  window.__ELDIRU_MOBILE_GEMINI_BRIDGE__ = true;

  let abortRequested = false;

  function sleep(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms));
  }

  function emitFlutter(handlerName, payload) {
    try {
      if (window.flutter_inappwebview && typeof window.flutter_inappwebview.callHandler === 'function') {
        window.flutter_inappwebview.callHandler(handlerName, payload);
      }
    } catch (_) {
      // Ignore if handler not registered
    }
  }

  function isVisible(el) {
    if (!el || el.hidden) return false;
    if (el.offsetParent !== null) return true;
    const rect = el.getBoundingClientRect?.();
    if (rect && rect.width > 0 && rect.height > 0) return true;
    if (typeof window.getComputedStyle === 'function') {
      const style = window.getComputedStyle(el);
      if (style && style.display !== 'none' && style.visibility !== 'hidden' && style.opacity !== '0') {
        return true;
      }
    }
    return false;
  }

  function getEditor() {
    const selectors = [
      'rich-textarea div[contenteditable="true"]',
      'div.ql-editor[contenteditable="true"]',
      'textarea[placeholder]',
      'div[role="textbox"][contenteditable="true"]',
      'div[contenteditable="true"]',
      'textarea'
    ];
    for (const sel of selectors) {
      const els = document.querySelectorAll(sel);
      for (const el of els) {
        if (el && isVisible(el) && !el.disabled && el.getAttribute('aria-disabled') !== 'true') {
          return el;
        }
      }
    }
    return null;
  }

  function getSendButton() {
    const selectors = [
      'button[aria-label*="Kirim" i]',
      'button[aria-label*="Send" i]',
      'button[aria-label*="Submit" i]',
      'button.send-button',
      'button[data-test-id="send-button"]',
      'button[data-testid*="send" i]',
      '.send-button-container button',
      'button[type="submit"]'
    ];
    for (const sel of selectors) {
      const btns = document.querySelectorAll(sel);
      for (const b of btns) {
        const label = String(b.getAttribute?.('aria-label') || '').toLowerCase();
        if (/stop|berhenti|hentikan|mic|mikrofon|voice|suara|cancel|batal/.test(label)) continue;
        const ariaDisabled = b.getAttribute('aria-disabled') === 'true';
        if (isVisible(b) && !b.disabled && !ariaDisabled) return b;
      }
    }
    return null;
  }

  function getStopButton() {
    const selectors = [
      'button[aria-label*="Berhenti" i]',
      'button[aria-label*="Stop" i]',
      'button[aria-label*="Hentikan" i]',
      'button[aria-label*="Cancel" i]',
      'button.stop-button',
      'button[data-test-id="stop-button"]',
      'button[data-testid*="stop" i]'
    ];
    for (const sel of selectors) {
      const btns = document.querySelectorAll(sel);
      for (const b of btns) {
        if (isVisible(b)) return b;
      }
    }
    return null;
  }

  function getModelResponseNodes() {
    const geminiNodes = Array.from(document.querySelectorAll('model-response'));
    if (geminiNodes.length > 0) return geminiNodes;
    // Antigravity Remote / generic chat assistant message nodes
    const remoteSelectors = [
      '[data-message-author="assistant"]',
      '[data-role="assistant"]',
      '[data-testid*="assistant-message" i]',
      'article[data-author="assistant"]',
      '.prose',
      '.markdown'
    ];
    for (const sel of remoteSelectors) {
      const nodes = Array.from(document.querySelectorAll(sel)).filter((n) => isVisible(n));
      if (nodes.length > 0) return nodes;
    }
    return [];
  }

  function domToMarkdown(node, listDepth = 0) {
    if (!node) return '';
    if (node.nodeType === Node.TEXT_NODE) {
      return (node.nodeValue || '').replace(/\s+/g, ' ');
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return '';

    const tag = node.tagName.toLowerCase();
    if (
      tag === 'script' ||
      tag === 'style' ||
      tag === 'button' ||
      tag === 'svg' ||
      tag === 'mat-icon' ||
      tag === 'model-thoughts'
    ) {
      return '';
    }

    const childrenMd = (depth = listDepth) =>
      Array.from(node.childNodes)
        .map((c) => domToMarkdown(c, depth))
        .join('');

    if (tag === 'br') return '\n';
    if (tag === 'hr') return '\n---\n\n';
    if (tag === 'strong' || tag === 'b') {
      const raw = childrenMd();
      const lead = /^\s/.test(raw) ? ' ' : '';
      const trail = /\s$/.test(raw) ? ' ' : '';
      const inner = raw.trim();
      return inner ? `${lead}**${inner}**${trail}` : '';
    }
    if (tag === 'em' || tag === 'i') {
      const raw = childrenMd();
      const lead = /^\s/.test(raw) ? ' ' : '';
      const trail = /\s$/.test(raw) ? ' ' : '';
      const inner = raw.trim();
      return inner ? `${lead}*${inner}*${trail}` : '';
    }
    if (tag === 'pre') {
      const codeEl = node.querySelector('code') || node;
      const cls = String(codeEl.className || '');
      const langMatch = cls.match(/language-([a-z0-9_+-]+)/i);
      const lang = langMatch ? langMatch[1] : '';
      const rawCode = (codeEl.textContent || '').replace(/^\n+|\n+$/g, '');
      return `\n\`\`\`${lang}\n${rawCode}\n\`\`\`\n\n`;
    }
    if (tag === 'code') {
      const inner = (node.textContent || '').trim();
      return inner ? `\`${inner}\`` : '';
    }
    if (tag === 'a') {
      let href = (node.getAttribute('href') || '').trim();
      if (/^https?:\/\/(?:www\.)?google\.com\/url\?/i.test(href)) {
        try {
          const parsed = new URL(href);
          const realTarget = parsed.searchParams.get('q') || parsed.searchParams.get('url');
          if (realTarget && /^https?:\/\//i.test(realTarget)) {
            href = realTarget;
          }
        } catch (_) {}
      }
      const label = childrenMd().trim() || href;
      if (href && /^https?:\/\//i.test(href)) {
        return `[${label}](${href})`;
      }
      return label;
    }
    if (/^h[1-6]$/.test(tag)) {
      const level = Number(tag.charAt(1));
      const inner = childrenMd().trim();
      return inner ? `\n${'#'.repeat(Math.min(level, 3))} ${inner}\n\n` : '';
    }
    if (tag === 'ul' || tag === 'ol') {
      const items = Array.from(node.children).filter((c) => c.tagName && c.tagName.toLowerCase() === 'li');
      const lines = items.map((li, idx) => {
        const prefix = tag === 'ol' ? `${idx + 1}. ` : `${'  '.repeat(listDepth)}- `;
        const body = Array.from(li.childNodes)
          .map((c) => domToMarkdown(c, listDepth + 1))
          .join('')
          .replace(/\n{2,}/g, '\n')
          .trim();
        return `${prefix}${body}`;
      });
      return `\n${lines.join('\n')}\n\n`;
    }
    if (tag === 'li') {
      const body = childrenMd(listDepth + 1).trim();
      return body ? `\n- ${body}` : '';
    }
    if (tag === 'p') {
      const inner = childrenMd().trim();
      return inner ? `${inner}\n\n` : '';
    }
    if (tag === 'blockquote') {
      const inner = childrenMd().trim();
      if (!inner) return '';
      return `\n> ${inner.replace(/\n/g, '\n> ')}\n\n`;
    }
    if (tag === 'tr') {
      const cells = Array.from(node.children)
        .filter((c) => c.tagName && /^(td|th)$/i.test(c.tagName))
        .map((c) => domToMarkdown(c, listDepth).replace(/\n+/g, ' ').trim());
      return cells.length ? `| ${cells.join(' | ')} |\n` : '';
    }
    if (tag === 'table') {
      const inner = childrenMd().trim();
      return inner ? `\n${inner}\n\n` : '';
    }
    if (tag === 'div' || tag === 'section' || tag === 'article') {
      const inner = childrenMd();
      return inner;
    }
    return childrenMd();
  }

  function cleanModelResponseText(el) {
    if (!el) return '';
    const contentEl =
      el.querySelector('message-content') ||
      el.querySelector('.message-content') ||
      el.querySelector('.model-response-text') ||
      el.querySelector('.markdown') ||
      el;
    const clone = contentEl.cloneNode(true);
    clone
      .querySelectorAll(
        '.visually-hidden, .cdk-visually-hidden, button, [role="button"]:not(a), mat-icon, svg, ' +
          '.response-actions, .code-block-decoration, .code-block-header, model-thoughts, .thought-container, .thoughts-container'
      )
      .forEach((n) => n.remove());
    let text = domToMarkdown(clone)
      .replace(/[ \t]+\n/g, '\n')
      .replace(/\n[ \t]+\n/g, '\n\n')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
    text = text.replace(/^(?:gemini\s+said|gemini\s+berkata|gemini)\s*[:\-–—]?\s*/i, '').trim();
    return text;
  }

  function base64ToFile(base64Data, filename, mimeType) {
    const clean = String(base64Data || '').replace(/^data:[^;]+;base64,/, '').replace(/\s+/g, '');
    const binary = atob(clean);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
    return new File([bytes], filename || 'materi.pdf', {
      type: mimeType || 'application/pdf',
      lastModified: Date.now()
    });
  }

  async function tryAttachFiles(attachments, editor) {
    if (!Array.isArray(attachments) || attachments.length === 0) return;
    const files = attachments
      .filter((a) => a && a.base64Data)
      .map((a) => base64ToFile(a.base64Data, a.name, a.mimeType));
    if (files.length === 0) return;

    const dt = new DataTransfer();
    for (const f of files) dt.items.add(f);

    const fileInput = document.querySelector('input[type="file"]');
    if (fileInput) {
      try {
        fileInput.files = dt.files;
        fileInput.dispatchEvent(new Event('input', { bubbles: true }));
        fileInput.dispatchEvent(new Event('change', { bubbles: true }));
        await sleep(1600);
        return;
      } catch (_) {}
    }

    try {
      editor?.focus?.();
      const pasteEvt = new ClipboardEvent('paste', {
        bubbles: true,
        cancelable: true,
        clipboardData: dt
      });
      (editor || document.body).dispatchEvent(pasteEvt);
      await sleep(1400);
    } catch (_) {}
  }

  window.__eldiruGeminiAbort = function () {
    abortRequested = true;
    const stopBtn = getStopButton();
    if (stopBtn) stopBtn.click();
  };

  window.__eldiruGeminiPing = function () {
    return {
      ok: true,
      ready: Boolean(getEditor()),
      url: window.location.href
    };
  };

  window.__eldiruGeminiAuthStatus = function () {
    const url = String(window.location.href || '');
    const lowerUrl = url.toLowerCase();
    if (
      lowerUrl.includes('accounts.google.com') ||
      lowerUrl.includes('/signin') ||
      lowerUrl.includes('servicelogin') ||
      lowerUrl.includes('support.google.com')
    ) {
      return { loggedIn: false, reason: 'auth_page', url };
    }

    const hasAccountAvatar = Boolean(
      document.querySelector(
        'a[aria-label*="Google Account" i], a[aria-label*="Akun Google" i], ' +
          'button[aria-label*="Google Account" i], button[aria-label*="Akun Google" i], ' +
          'img[src*="lh3.googleusercontent.com/a/"], img[src*="lh3.googleusercontent.com/ogw/"]'
      )
    );
    if (hasAccountAvatar) {
      return { loggedIn: true, reason: 'avatar_detected', url };
    }

    const signInEls = Array.from(
      document.querySelectorAll('a[href*="accounts.google.com"], a[href*="ServiceLogin"], button, a')
    );
    const hasSignInBtn = signInEls.some((el) => {
      if (!isVisible(el)) return false;
      const href = String(el.getAttribute('href') || '').toLowerCase();
      if (href.includes('accounts.google.com/servicelogin') || href.includes('accounts.google.com/v3/signin')) {
        return true;
      }
      const txt = (el.textContent || '').trim().toLowerCase();
      return txt === 'sign in' || txt === 'masuk' || txt === 'login';
    });
    if (hasSignInBtn) {
      return { loggedIn: false, reason: 'signin_button_detected', url };
    }

    return { loggedIn: false, reason: 'unverified', url };
  };

  window.__eldiruGeminiSolve = async function (payload) {
    abortRequested = false;
    const { solveId, prompt, attachments = [], timeoutMs = 200000 } = payload || {};

    try {
      emitFlutter('onGeminiProgress', { solveId, statusText: 'Mencari kotak input Gemini Web...' });
      let editor = null;
      const edStart = Date.now();
      while (Date.now() - edStart < 15000) {
        if (abortRequested) throw new Error('Proses Gemini Web dibatalkan.');
        editor = getEditor();
        if (editor) break;
        await sleep(250);
      }
      if (!editor) {
        throw new Error('Kotak input Gemini Web tidak ditemukan. Pastikan sudah login Google di tab Gemini.');
      }

      if (attachments.length > 0) {
        emitFlutter('onGeminiProgress', {
          solveId,
          statusText: `Melampirkan ${attachments.length} file materi ke Gemini Web...`
        });
        await tryAttachFiles(attachments, editor);
      }

      const beforeCount = document.querySelectorAll('model-response').length;
      emitFlutter('onGeminiProgress', { solveId, statusText: 'Mengirim prompt soal ke Gemini Web...' });

      editor.focus();
      if (editor.tagName === 'TEXTAREA') {
        editor.value = prompt;
      } else {
        editor.textContent = '';
        const p = document.createElement('p');
        p.textContent = prompt;
        editor.appendChild(p);
      }
      editor.dispatchEvent(new InputEvent('input', { bubbles: true, cancelable: true, inputType: 'insertText', data: prompt }));
      editor.dispatchEvent(new Event('input', { bubbles: true }));
      editor.dispatchEvent(new Event('change', { bubbles: true }));

      await sleep(550);
      let sendBtn = null;
      for (let i = 0; i < 16; i += 1) {
        sendBtn = getSendButton();
        if (sendBtn) break;
        await sleep(250);
      }
      if (sendBtn) {
        sendBtn.click();
      } else {
        editor.dispatchEvent(
          new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true })
        );
      }

      const totalStart = Date.now();
      let targetEl = null;
      while (Date.now() - totalStart < timeoutMs) {
        if (abortRequested) throw new Error('Proses Gemini Web dibatalkan.');
        const all = Array.from(document.querySelectorAll('model-response'));
        if (all.length > beforeCount) {
          targetEl = all[all.length - 1];
          break;
        }
        await sleep(260);
      }
      if (!targetEl) {
        throw new Error('Respons baru Gemini Web tidak muncul. Pastikan akun Google sudah login.');
      }

      let lastLen = 0;
      let lastChange = Date.now();
      let lastEmit = 0;
      while (Date.now() - totalStart < timeoutMs) {
        if (abortRequested) throw new Error('Proses Gemini Web dibatalkan.');
        const text = cleanModelResponseText(targetEl);
        const hasStop = Boolean(getStopButton());
        if (text.length !== lastLen) {
          lastLen = text.length;
          lastChange = Date.now();
        }
        const now = Date.now();
        if (now - lastEmit > 900) {
          lastEmit = now;
          emitFlutter('onGeminiProgress', {
            solveId,
            statusText: hasStop
              ? `Gemini Web menulis jawaban (${lastLen} kar)...`
              : `Memfinalisasi jawaban (${lastLen} kar)...`
          });
        }
        const hasActions = Boolean(
          targetEl.querySelector('.response-actions, message-actions, button[aria-label*="Copy" i], button[aria-label*="Salin" i]')
        );
        const looksJson = /"answers"\s*:\s*\{[\s\S]*\}\s*\}\s*`{0,3}\s*$/.test(text.trim());
        if (!hasStop && lastLen > 0) {
          if ((hasActions && now - lastChange > 1100) || (looksJson && now - lastChange > 1600) || now - lastChange > 3000) {
            break;
          }
        }
        await sleep(250);
      }

      const finalText = cleanModelResponseText(targetEl);
      if (!finalText) throw new Error('Gemini Web selesai tetapi jawaban kosong.');
      emitFlutter('onGeminiDone', { solveId, text: finalText });
    } catch (err) {
      emitFlutter('onGeminiError', { solveId, error: err?.message || 'Gagal menjalankan Gemini Web.' });
    }
  };

  /**
   * Sends an interactive message + optional file attachments straight into the visible
   * Gemini Web composer (used by Eldiru Skill, Bedah Tugas, and Tool Result feedback).
   */
  window.__eldiruGeminiSendMessage = async function (payload) {
    const { prompt = '', attachments = [], autoSend = true } = payload || {};
    try {
      let editor = null;
      const start = Date.now();
      while (Date.now() - start < 10000) {
        editor = getEditor();
        if (editor) break;
        await sleep(220);
      }
      if (!editor) {
        return { ok: false, error: 'Kotak input Gemini Web belum siap. Pastikan sudah login akun Google.' };
      }

      if (Array.isArray(attachments) && attachments.length > 0) {
        await tryAttachFiles(attachments, editor);
      }

      if (prompt) {
        editor.focus();
        if (editor.tagName === 'TEXTAREA') {
          const nativeSetter = Object.getOwnPropertyDescriptor(window.HTMLTextAreaElement.prototype, 'value')?.set;
          if (nativeSetter) {
            nativeSetter.call(editor, prompt);
          } else {
            editor.value = prompt;
          }
        } else {
          editor.textContent = '';
          const lines = String(prompt).split('\n');
          for (const line of lines) {
            const p = document.createElement('p');
            p.textContent = line || '\u00A0';
            editor.appendChild(p);
          }
        }
        editor.dispatchEvent(new InputEvent('input', { bubbles: true, cancelable: true, inputType: 'insertText', data: prompt }));
        editor.dispatchEvent(new Event('input', { bubbles: true }));
        editor.dispatchEvent(new Event('change', { bubbles: true }));
      }

      if (autoSend) {
        await sleep(450);
        let sendBtn = null;
        for (let i = 0; i < 14; i += 1) {
          sendBtn = getSendButton();
          if (sendBtn) break;
          await sleep(220);
        }
        if (sendBtn) {
          sendBtn.click();
        } else {
          editor.dispatchEvent(
            new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true })
          );
        }
      }
      return { ok: true };
    } catch (err) {
      return { ok: false, error: err?.message || 'Gagal mengirim pesan ke Gemini Web.' };
    }
  };

  // ==================== ON-DEVICE ELDIRU SKILL AUTO-TOOL OBSERVER ====================
  let skillAutoWatch = false;
  let skillTimer = null;
  let lastSeenModelCount = 0;
  let lastResponseStableAt = 0;
  let lastObservedText = '';
  const handledToolFingerprints = new Set();

  function extractEldiruToolCall(text) {
    if (!text || !text.includes('eldiru_tool')) return null;
    // Prefer fenced block ```eldiru-tool or ```json
    const fencedRe = /```(?:eldiru-tool|json)?\s*(\{[\s\S]*?"eldiru_tool"[\s\S]*?\})\s*```/gi;
    let m;
    let lastMatch = null;
    while ((m = fencedRe.exec(text)) !== null) {
      lastMatch = m[1];
    }
    const rawCandidate = lastMatch || (() => {
      const inline = text.match(/\{\s*"eldiru_tool"\s*:[^}]+\}/);
      return inline ? inline[0] : null;
    })();
    if (!rawCandidate) return null;
    try {
      const parsed = JSON.parse(rawCandidate);
      if (parsed && typeof parsed.eldiru_tool === 'string' && parsed.eldiru_tool.trim()) {
        return {
          tool: parsed.eldiru_tool.trim(),
          args: parsed,
          raw: rawCandidate
        };
      }
    } catch (_) {}
    return null;
  }

  function pollForSkillToolCalls() {
    if (!skillAutoWatch) return;
    if (getStopButton()) {
      lastResponseStableAt = 0;
      return;
    }
    const responses = getModelResponseNodes();
    if (responses.length === 0) return;

    const latest = responses[responses.length - 1];
    const text = cleanModelResponseText(latest);
    if (!text) return;

    if (text !== lastObservedText || responses.length !== lastSeenModelCount) {
      lastObservedText = text;
      lastSeenModelCount = responses.length;
      lastResponseStableAt = Date.now();
      return;
    }

    // Require ~1.1s stability after streaming ends before triggering tool call
    if (!lastResponseStableAt || Date.now() - lastResponseStableAt < 1100) return;

    const call = extractEldiruToolCall(text);
    if (!call) return;

    const fp = `${responses.length}:${call.tool}:${call.raw}`;
    if (handledToolFingerprints.has(fp)) return;
    handledToolFingerprints.add(fp);

    emitFlutter('onEldiruSkillToolCall', {
      callId: `skill_${Date.now()}`,
      tool: call.tool,
      args: call.args
    });
  }

  window.__eldiruSkillSetAutoWatch = function (enabled) {
    skillAutoWatch = Boolean(enabled);
    if (skillAutoWatch) {
      // Snapshot existing responses so historical tool blocks aren't re-executed
      const existing = getModelResponseNodes();
      lastSeenModelCount = existing.length;
      if (existing.length > 0) {
        const txt = cleanModelResponseText(existing[existing.length - 1]);
        const oldCall = extractEldiruToolCall(txt);
        if (oldCall) {
          handledToolFingerprints.add(`${existing.length}:${oldCall.tool}:${oldCall.raw}`);
        }
      }
      if (!skillTimer) {
        skillTimer = setInterval(pollForSkillToolCalls, 650);
      }
    } else if (skillTimer) {
      clearInterval(skillTimer);
      skillTimer = null;
    }
    return { ok: true, autoWatch: skillAutoWatch };
  };
})();
