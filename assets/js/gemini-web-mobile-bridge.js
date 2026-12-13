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

  // Keep Page Visibility & rAF schedulers active even when the native WebView sits behind another Flutter layer
  (function installAlwaysVisibleAndRafShim() {
    try {
      const defineFalse = (prop) => {
        try {
          Object.defineProperty(document, prop, { get: () => false, configurable: true });
        } catch (_) {}
      };
      const defineVisible = (prop) => {
        try {
          Object.defineProperty(document, prop, { get: () => 'visible', configurable: true });
        } catch (_) {}
      };
      defineFalse('hidden');
      defineFalse('webkitHidden');
      defineVisible('visibilityState');
      defineVisible('webkitVisibilityState');
      try {
        Object.defineProperty(document, 'hasFocus', { value: () => true, configurable: true });
      } catch (_) {}

      if (!window.__eldiruPendingRafQueue) {
        const nativeRaf =
          typeof window.requestAnimationFrame === 'function' ? window.requestAnimationFrame.bind(window) : null;
        const nativeCancel =
          typeof window.cancelAnimationFrame === 'function' ? window.cancelAnimationFrame.bind(window) : null;
        const pending = new Map();
        let nextRafId = 1000;

        window.__eldiruFlushFrames = function () {
          const entries = Array.from(pending.entries());
          if (entries.length === 0) return 0;
          const now = typeof performance !== 'undefined' && performance.now ? performance.now() : Date.now();
          let ran = 0;
          for (const [id, entry] of entries) {
            if (!pending.has(id)) continue;
            pending.delete(id);
            if (entry.timerId) clearTimeout(entry.timerId);
            if (entry.nativeId && nativeCancel) {
              try {
                nativeCancel(entry.nativeId);
              } catch (_) {}
            }
            ran += 1;
            try {
              entry.cb(now);
            } catch (_) {}
          }
          return ran;
        };

        window.__eldiruPendingRafQueue = pending;
        window.requestAnimationFrame = function (cb) {
          const id = ++nextRafId;
          const entry = { cb, timerId: null, nativeId: null };
          const fire = () => {
            if (!pending.has(id)) return;
            pending.delete(id);
            if (entry.timerId) clearTimeout(entry.timerId);
            if (entry.nativeId && nativeCancel) {
              try {
                nativeCancel(entry.nativeId);
              } catch (_) {}
            }
            const now = typeof performance !== 'undefined' && performance.now ? performance.now() : Date.now();
            try {
              cb(now);
            } catch (_) {}
          };
          pending.set(id, entry);
          if (nativeRaf) {
            try {
              entry.nativeId = nativeRaf(fire);
            } catch (_) {}
          }
          // Fallback timer ensures Angular/Quill/Wiz never freezes when WebKit/Chromium suspends occluded rAF!
          entry.timerId = setTimeout(fire, 24);
          return id;
        };

        window.cancelAnimationFrame = function (id) {
          const entry = pending.get(id);
          if (!entry) return;
          pending.delete(id);
          if (entry.timerId) clearTimeout(entry.timerId);
          if (entry.nativeId && nativeCancel) {
            try {
              nativeCancel(entry.nativeId);
            } catch (_) {}
          }
        };
      }
    } catch (_) {}
  })();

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
      '[role="button"][aria-label*="Kirim" i]',
      '[role="button"][aria-label*="Send" i]',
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
        if (/stop|berhenti|hentikan|mic|mikrofon|voice|suara|live|cancel|batal|tools|upload|attach|lampir|tambah/.test(label)) {
          continue;
        }
        const ariaDisabled = b.getAttribute('aria-disabled') === 'true';
        if (isVisible(b) && !b.disabled && !ariaDisabled) return b;
      }
    }
    // Fallback: inspect visible buttons near the composer carrying a 'send' or 'arrow_upward' icon
    const composerRoot =
      document.querySelector('input-container, .input-area, .input-box, rich-textarea')?.closest?.('form, div[class*="input" i]') ||
      document;
    const allBtns = composerRoot.querySelectorAll('button, [role="button"]');
    for (const b of allBtns) {
      const ariaDisabled = b.getAttribute('aria-disabled') === 'true';
      if (!isVisible(b) || b.disabled || ariaDisabled) continue;
      const label = String(b.getAttribute?.('aria-label') || b.getAttribute?.('mattooltip') || '').toLowerCase();
      if (/stop|berhenti|hentikan|mic|mikrofon|voice|suara|live|cancel|batal|add|tambah|upload|camera|galeri/.test(label)) {
        continue;
      }
      const iconEl = b.querySelector('mat-icon, svg');
      const iconName = String(
        iconEl?.getAttribute?.('fonticon') ||
          iconEl?.getAttribute?.('data-mat-icon-name') ||
          iconEl?.textContent ||
          ''
      )
        .trim()
        .toLowerCase();
      if (iconName === 'send' || iconName === 'arrow_upward' || iconName.includes('send')) {
        return b;
      }
    }
    return null;
  }

  function clickButtonReliably(btn) {
    if (!btn) return false;
    try {
      btn.focus?.();
    } catch (_) {}
    for (const evtName of ['pointerdown', 'mousedown', 'pointerup', 'mouseup']) {
      try {
        btn.dispatchEvent(new PointerEvent(evtName, { bubbles: true, cancelable: true, view: window }));
      } catch (_) {
        try {
          btn.dispatchEvent(new MouseEvent(evtName, { bubbles: true, cancelable: true, view: window }));
        } catch (__) {}
      }
    }
    try {
      btn.click();
      return true;
    } catch (_) {
      return false;
    }
  }

  function getPromptVerificationLen(text) {
    return String(text || '').replace(/[\u00A0\u200B\s]/g, '').length;
  }

  function verifyEditorHasPrompt(editor, expectedText) {
    const cleanExpected = String(expectedText || '').replace(/[\u00A0\u200B\s]/g, '');
    if (!cleanExpected) return true;
    if (!editor || !document.contains(editor)) return false;
    const rawActual = editor.tagName === 'TEXTAREA' ? editor.value : editor.textContent;
    const cleanActual = String(rawActual || '').replace(/[\u00A0\u200B\s]/g, '');
    const minLen = Math.max(1, Math.floor(cleanExpected.length * 0.85));
    if (cleanActual.length < minLen) return false;
    const tailLen = Math.min(20, cleanExpected.length);
    const tail = cleanExpected.slice(-tailLen);
    return cleanActual.includes(tail);
  }

  function setEditorTextSafely(editor, text) {
    if (!editor || !document.contains(editor)) return false;
    const targetText = String(text || '');
    try {
      editor.click?.();
    } catch (_) {}
    try {
      editor.focus?.();
    } catch (_) {}

    if (editor.tagName === 'TEXTAREA') {
      const nativeSetter = Object.getOwnPropertyDescriptor(window.HTMLTextAreaElement.prototype, 'value')?.set;
      if (nativeSetter) {
        nativeSetter.call(editor, targetText);
      } else {
        editor.value = targetText;
      }
      try {
        editor.dispatchEvent(new InputEvent('input', { bubbles: true, cancelable: true, inputType: 'insertText', data: targetText }));
      } catch (_) {}
      editor.dispatchEvent(new Event('input', { bubbles: true }));
      editor.dispatchEvent(new Event('change', { bubbles: true }));
      return true;
    }

    let execWorked = false;
    if (targetText.length <= 1200) {
      try {
        const sel = window.getSelection();
        const range = document.createRange();
        range.selectNodeContents(editor);
        sel?.removeAllRanges();
        sel?.addRange(range);
        document.execCommand('selectAll', false, null);
        execWorked = document.execCommand('insertText', false, targetText);
      } catch (_) {
        execWorked = false;
      }
    }

    if (!execWorked || !verifyEditorHasPrompt(editor, targetText)) {
      const frag = document.createDocumentFragment();
      const lines = targetText.split('\n');
      for (const line of lines) {
        const p = document.createElement('p');
        if (line) {
          p.textContent = line;
        } else {
          p.appendChild(document.createElement('br'));
        }
        frag.appendChild(p);
      }
      while (editor.firstChild) editor.removeChild(editor.firstChild);
      editor.appendChild(frag);
      editor.classList?.remove('ql-blank');
    }

    try {
      const sel = window.getSelection();
      const range = document.createRange();
      range.selectNodeContents(editor);
      range.collapse(false);
      sel?.removeAllRanges();
      sel?.addRange(range);
    } catch (_) {}

    const richHost = editor.closest?.('rich-textarea');
    try {
      editor.dispatchEvent(new InputEvent('beforeinput', { bubbles: true, cancelable: true, inputType: 'insertText', data: targetText }));
    } catch (_) {}
    try {
      editor.dispatchEvent(new InputEvent('input', { bubbles: true, cancelable: true, inputType: 'insertText', data: targetText }));
    } catch (_) {
      editor.dispatchEvent(new Event('input', { bubbles: true }));
    }
    editor.dispatchEvent(new Event('input', { bubbles: true }));
    editor.dispatchEvent(new Event('change', { bubbles: true }));
    editor.dispatchEvent(new KeyboardEvent('keyup', { key: ' ', code: 'Space', bubbles: true }));
    if (richHost) {
      richHost.dispatchEvent(new Event('input', { bubbles: true }));
      richHost.dispatchEvent(new Event('change', { bubbles: true }));
    }
    try {
      window.__eldiruFlushFrames?.();
    } catch (_) {}
    return verifyEditorHasPrompt(editor, targetText);
  }

  function nudgeEditorForAngular(editor) {
    if (!editor) return;
    try {
      editor.classList?.remove('ql-blank');
      editor.focus?.();
      editor.dispatchEvent(new InputEvent('input', { bubbles: true, cancelable: true, inputType: 'insertText', data: '' }));
    } catch (_) {}
    editor.dispatchEvent(new Event('input', { bubbles: true }));
    editor.dispatchEvent(new Event('change', { bubbles: true }));
    editor.dispatchEvent(new KeyboardEvent('keyup', { key: ' ', code: 'Space', bubbles: true }));
    editor.closest?.('rich-textarea')?.dispatchEvent(new Event('input', { bubbles: true }));
    try {
      window.__eldiruFlushFrames?.();
    } catch (_) {}
  }

  function getEditorCleanLength(editor) {
    if (!editor) return 0;
    const raw = editor.tagName === 'TEXTAREA' ? editor.value : editor.textContent;
    return String(raw || '').replace(/[\u00A0\u200B\s]/g, '').length;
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

  function pickBestFileInput(attachments) {
    const inputs = Array.from(document.querySelectorAll('input[type="file"]'));
    if (inputs.length === 0) return null;
    const needsNonImage = (attachments || []).some((a) => {
      const m = String(a?.mimeType || '').toLowerCase();
      return m && !m.startsWith('image/');
    });
    if (needsNonImage) {
      const preferred = inputs.find((inp) => {
        const acc = String(inp.getAttribute('accept') || '').toLowerCase();
        if (!acc || acc.includes('*/*') || acc.includes('pdf') || acc.includes('application')) return true;
        return !acc.includes('image/');
      });
      if (preferred) return preferred;
    }
    return inputs[0];
  }

  function isAttachmentUploadBusy() {
    const root =
      document.querySelector('input-container, .input-area, .input-box, rich-textarea')?.closest?.('form, div[class*="input" i]') ||
      document;
    const indicators = root.querySelectorAll(
      '[role="progressbar"], mat-progress-bar, mat-progress-spinner, [class*="uploading" i], [class*="spinner" i]'
    );
    for (const el of indicators) {
      if (isVisible(el)) return true;
    }
    return false;
  }

  function hasAttachmentChip() {
    const root =
      document.querySelector('input-container, .input-area, .input-box, rich-textarea')?.closest?.('form, div[class*="input" i]') ||
      document;
    const chips = root.querySelectorAll(
      'uploader-file-preview, file-preview, [class*="file-preview" i], [data-test-id*="file" i], [aria-label*="Remove file" i], [aria-label*="Hapus file" i]'
    );
    for (const el of chips) {
      if (isVisible(el)) return true;
    }
    return false;
  }

  async function tryAttachFiles(attachments, editor, skipWait = false) {
    if (!Array.isArray(attachments) || attachments.length === 0) return false;
    const files = attachments
      .filter((a) => a && a.base64Data)
      .map((a) => base64ToFile(a.base64Data, a.name, a.mimeType));
    if (files.length === 0) return false;

    const dt = new DataTransfer();
    for (const f of files) dt.items.add(f);

    let triggered = false;
    const fileInput = pickBestFileInput(attachments);
    if (fileInput) {
      try {
        fileInput.files = dt.files;
        fileInput.dispatchEvent(new Event('input', { bubbles: true }));
        fileInput.dispatchEvent(new Event('change', { bubbles: true }));
        triggered = true;
      } catch (_) {}
    }

    if (!triggered) {
      try {
        editor?.focus?.();
        const pasteEvt = new ClipboardEvent('paste', {
          bubbles: true,
          cancelable: true,
          clipboardData: dt
        });
        (editor || document.body).dispatchEvent(pasteEvt);
        triggered = true;
      } catch (_) {}
    }

    if (triggered && !skipWait) {
      const start = Date.now();
      await sleep(1200);
      while (Date.now() - start < 5200) {
        if (!isAttachmentUploadBusy() && (hasAttachmentChip() || Date.now() - start >= 2000)) {
          break;
        }
        await sleep(250);
      }
    }
    return triggered;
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

  window.__eldiruGeminiChatState = function () {
    const url = String(window.location.href || '');
    const path = String(window.location.pathname || '');
    const auth =
      typeof window.__eldiruGeminiAuthStatus === 'function' ? window.__eldiruGeminiAuthStatus() : { loggedIn: true };
    const turnCount =
      getModelResponseNodes().length +
      document.querySelectorAll('user-query, .user-query, [data-message-author="user"]').length;
    const hasChatIdInPath = /^\/(?:u\/\d+\/)?app\/[a-zA-Z0-9_-]{4,}/i.test(path);
    const busy = typeof isAttachmentUploadBusy === 'function' ? isAttachmentUploadBusy() : false;
    return {
      url,
      path,
      turnCount,
      hasChatIdInPath,
      hasEditor: Boolean(getEditor()),
      hasBusySpinner: busy,
      isFreshEmpty: !hasChatIdInPath && turnCount === 0 && Boolean(getEditor()),
      needsLogin: !auth.loggedIn && (auth.reason === 'auth_page' || auth.reason === 'signin_button_detected')
    };
  };

  window.__eldiruGeminiClickNewChat = function () {
    const selectors = [
      'button[aria-label*="New chat" i]',
      'button[aria-label*="Chat baru" i]',
      'button[aria-label*="Percakapan baru" i]',
      'a[aria-label*="New chat" i]',
      'a[aria-label*="Chat baru" i]',
      'a[aria-label*="Percakapan baru" i]',
      '[data-test-id="new-chat-button"] button',
      '[data-test-id="new-chat-button"]',
      '[data-test-id*="new-chat" i]',
      'a[href="/app"]',
      'a[href="/app?"]'
    ];
    for (const sel of selectors) {
      const els = document.querySelectorAll(sel);
      for (const el of els) {
        if (isVisible(el) && !el.disabled && el.getAttribute('aria-disabled') !== 'true') {
          clickButtonReliably(el);
          return { clicked: true, selector: sel };
        }
      }
    }
    return { clicked: false };
  };

  // ==================== DART-ORCHESTRATED ATOMIC SOLVE MACHINE (IMMUNE TO WEBVIEW SLEEP) ====================
  let activeSolveState = null;

  window.__eldiruGeminiInitSolve = async function (payload) {
    abortRequested = false;
    try {
      window.__eldiruFlushFrames?.();
    } catch (_) {}

    const { solveId, prompt = '', attachments = [] } = payload || {};
    const auth = typeof window.__eldiruGeminiAuthStatus === 'function' ? window.__eldiruGeminiAuthStatus() : { loggedIn: true };
    if (!auth.loggedIn && (auth.reason === 'auth_page' || auth.reason === 'signin_button_detected')) {
      return {
        ok: false,
        needsLogin: true,
        error: 'Akun Google di Gemini Web belum login. Silakan login terlebih dahulu.'
      };
    }

    const editor = getEditor();
    if (!editor) {
      return { ok: true, editorReady: false };
    }

    const hasAttachments = Array.isArray(attachments) && attachments.some((a) => a && a.base64Data);
    const beforeCount = getModelResponseNodes().length;
    const now = Date.now();

    if (hasAttachments) {
      // Attach files first WITHOUT blocking JS sleep; __eldiruGeminiStep waits for upload completion,
      // then queries a fresh editor and verifies the full prompt text before ever clicking Send.
      await tryAttachFiles(attachments, editor, true);
    } else {
      setEditorTextSafely(editor, prompt);
    }

    activeSolveState = {
      solveId,
      prompt: String(prompt || ''),
      hasAttachments,
      attachDone: !hasAttachments,
      attachStartedAt: now,
      textInjectedAt: hasAttachments ? 0 : now,
      textSettledBeforeClick: false,
      beforeCount,
      startedAt: now,
      clickAttempts: 0,
      lastClickAt: 0,
      sentConfirmed: false,
      lastLen: 0,
      lastChangeAt: now
    };

    return {
      ok: true,
      editorReady: true,
      clickedImmediately: false,
      hasAttachments,
      editorLen: getEditorCleanLength(editor)
    };
  };

  window.__eldiruGeminiStep = function (solveId) {
    if (abortRequested) {
      return { phase: 'error', error: 'Proses Gemini Web dibatalkan.' };
    }
    try {
      window.__eldiruFlushFrames?.();
    } catch (_) {}

    const st = activeSolveState;
    if (!st || st.solveId !== solveId) {
      return { phase: 'error', error: 'Sesi solve Gemini Web tidak ditemukan.' };
    }

    const now = Date.now();

    // 0. If PDF/files were attached, wait for Gemini uploader to settle BEFORE injecting text & clicking Send!
    // Otherwise Send is already enabled by the PDF alone and clicking early submits ONLY the PDF with empty text!
    if (!st.attachDone) {
      const attachElapsed = now - st.attachStartedAt;
      const busy = isAttachmentUploadBusy();
      const chipReady = hasAttachmentChip();
      const readyToInjectText =
        (!busy && chipReady && attachElapsed >= 1200) ||
        (!busy && attachElapsed >= 2200) ||
        attachElapsed >= 5500;
      if (!readyToInjectText) {
        return {
          phase: 'attaching',
          statusText: 'Mengunggah file konteks PDF ke Gemini Web...'
        };
      }
      st.attachDone = true;
      st.beforeCount = getModelResponseNodes().length;
      const freshEditor = getEditor();
      if (freshEditor && st.prompt.trim().length > 0) {
        setEditorTextSafely(freshEditor, st.prompt);
      }
      st.textInjectedAt = now;
      st.textSettledBeforeClick = false;
      return {
        phase: 'sending',
        attempt: 0,
        statusText: 'Menuliskan pertanyaan kuis ke kolom Gemini Web...'
      };
    }

    const responses = getModelResponseNodes();
    const hasStop = Boolean(getStopButton());
    const editor = getEditor();
    const editorLen = getEditorCleanLength(editor);
    const hasExpectedPrompt = verifyEditorHasPrompt(editor, st.prompt);
    const hasNewResponse = responses.length > st.beforeCount;

    // 1. Confirm whether Gemini actually accepted BOTH prompt text + PDF together
    if (!st.sentConfirmed) {
      const editorCleared = Boolean(editor) && (editorLen === 0 || editor.classList?.contains('ql-blank'));
      if (hasNewResponse || hasStop || (st.clickAttempts > 0 && st.textSettledBeforeClick && editorCleared)) {
        st.sentConfirmed = true;
      } else {
        // CRITICAL GUARD: NEVER allow clicking Send while the prompt text is missing/incomplete in the live editor!
        if (editor && st.prompt.trim().length > 0 && !hasExpectedPrompt) {
          setEditorTextSafely(editor, st.prompt);
          st.textInjectedAt = now;
          st.textSettledBeforeClick = false;
          return {
            phase: 'sending',
            attempt: st.clickAttempts,
            statusText: 'Memastikan teks pertanyaan & file konteks siap...'
          };
        }

        if (editor) {
          nudgeEditorForAngular(editor);
          if (st.textInjectedAt === 0) st.textInjectedAt = now;
        }

        // Wait for Angular/Quill Zone microtasks to sync the DOM text before the first Send click
        const requiredSettleMs = st.hasAttachments ? 850 : 450;
        if (now - st.textInjectedAt < requiredSettleMs) {
          return {
            phase: 'sending',
            attempt: st.clickAttempts,
            statusText: 'Menyinkronkan pertanyaan dengan Gemini Web...'
          };
        }

        st.textSettledBeforeClick = true;

        // Cooldown 750ms between click attempts so we never double-submit while Angular transitions
        if (now - st.lastClickAt >= 750 && (!st.hasAttachments || !isAttachmentUploadBusy())) {
          const sendBtn = getSendButton();
          if (sendBtn && hasExpectedPrompt) {
            st.clickAttempts += 1;
            st.lastClickAt = now;
            clickButtonReliably(sendBtn);
            return {
              phase: 'sending',
              attempt: st.clickAttempts,
              statusText: st.clickAttempts > 1
                ? `Memastikan prompt terkirim ke Gemini Web (percobaan ${st.clickAttempts})...`
                : 'Mengirim pertanyaan & konteks ke Gemini Web...'
            };
          } else if (editor && hasExpectedPrompt && now - st.textInjectedAt > 3000) {
            st.clickAttempts += 1;
            st.lastClickAt = now;
            editor.dispatchEvent(
              new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, ctrlKey: true, bubbles: true })
            );
            editor.dispatchEvent(
              new KeyboardEvent('keydown', { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, metaKey: true, bubbles: true })
            );
          }
        }
        return {
          phase: 'sending',
          attempt: st.clickAttempts,
          statusText: editor ? 'Menyiapkan tombol kirim Gemini Web...' : 'Menunggu antarmuka Gemini Web siap...'
        };
      }
    }

    // 2. Sent is confirmed! Wait for new model-response or streaming completion
    if (!hasNewResponse) {
      return {
        phase: 'waiting_response',
        statusText: 'Gemini Web sedang memproses permintaan...'
      };
    }

    const targetEl = responses[responses.length - 1];
    const text = cleanModelResponseText(targetEl);
    if (text.length !== st.lastLen) {
      st.lastLen = text.length;
      st.lastChangeAt = now;
    }

    const hasActions = Boolean(
      targetEl.querySelector('.response-actions, message-actions, button[aria-label*="Copy" i], button[aria-label*="Salin" i]')
    );
    const looksJson = /"answers"\s*:\s*\{[\s\S]*\}\s*\}\s*`{0,3}\s*$/.test(text.trim());
    if (!hasStop && st.lastLen > 0) {
      if ((hasActions && now - st.lastChangeAt > 950) || (looksJson && now - st.lastChangeAt > 1400) || now - st.lastChangeAt > 2600) {
        return { phase: 'done', text };
      }
    }

    return {
      phase: 'streaming',
      charCount: st.lastLen,
      statusText: hasStop
        ? `Gemini Web menulis jawaban (${st.lastLen} kar)...`
        : st.lastLen > 0
          ? `Memfinalisasi jawaban (${st.lastLen} kar)...`
          : 'Menunggu Gemini Web mulai menulis...'
    };
  };

  window.__eldiruGeminiSolve = async function (payload) {
    abortRequested = false;
    const { solveId, prompt, attachments = [], timeoutMs = 200000 } = payload || {};

    try {
      emitFlutter('onGeminiProgress', { solveId, statusText: 'Mencari kotak input Gemini Web...' });
      let initRes = null;
      const edStart = Date.now();
      while (Date.now() - edStart < 15000) {
        if (abortRequested) throw new Error('Proses Gemini Web dibatalkan.');
        initRes = await window.__eldiruGeminiInitSolve({ solveId, prompt, attachments });
        if (initRes.needsLogin) throw new Error(initRes.error || 'Akun Google belum login.');
        if (initRes.editorReady) break;
        await sleep(250);
      }
      if (!initRes || !initRes.editorReady) {
        throw new Error('Kotak input Gemini Web tidak ditemukan. Pastikan sudah login Google di tab Gemini.');
      }

      const totalStart = Date.now();
      while (Date.now() - totalStart < timeoutMs) {
        const step = window.__eldiruGeminiStep(solveId);
        if (step.phase === 'error') throw new Error(step.error || 'Gagal menjalankan Gemini Web.');
        if (step.phase === 'done') {
          emitFlutter('onGeminiDone', { solveId, text: step.text });
          return;
        }
        if (step.statusText) {
          emitFlutter('onGeminiProgress', { solveId, statusText: step.statusText });
        }
        await sleep(250);
      }
      throw new Error('Timeout menunggu jawaban Gemini Web.');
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
        await tryAttachFiles(attachments, editor, false);
        editor = getEditor();
      }

      const beforeCount = getModelResponseNodes().length;
      if (prompt && editor) {
        setEditorTextSafely(editor, prompt);
        await sleep(750);
        editor = getEditor();
        if (editor && !verifyEditorHasPrompt(editor, prompt)) {
          setEditorTextSafely(editor, prompt);
          await sleep(650);
        }
      }

      if (autoSend) {
        for (let i = 0; i < 20; i += 1) {
          editor = getEditor();
          if (getModelResponseNodes().length > beforeCount || getStopButton() || (i > 0 && getEditorCleanLength(editor) === 0)) {
            return { ok: true };
          }
          if (prompt && editor && !verifyEditorHasPrompt(editor, prompt) && i === 0) {
            setEditorTextSafely(editor, prompt);
            await sleep(500);
            continue;
          }
          nudgeEditorForAngular(editor);
          const sendBtn = getSendButton();
          if (sendBtn) {
            clickButtonReliably(sendBtn);
          }
          await sleep(300);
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
