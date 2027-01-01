/* Dark Matter landing page — small, dependency-free progressive enhancement. */
(() => {
  'use strict';

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const reduceMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
  const root = document.documentElement;

  const FALLBACK_ASSET_BASE = 'https://github.com/hamed-iam/darkmatter/releases/download/v0.6.2';
  const FALLBACK_RELEASE = {
    tag_name: 'v0.6.2',
    name: 'Dark Matter v0.6.2',
    published_at: '2027-01-01T09:04:01Z',
    html_url: 'https://github.com/hamed-iam/darkmatter/releases/tag/v0.6.2',
    body: 'Shows the real sign-in error when credentials are rejected instead of reporting an expired session.\n\n**Full Changelog**: https://github.com/hamed-iam/darkmatter/compare/v0.6.1...v0.6.2',
    prerelease: false,
    draft: false,
    assets: [
      { name: 'DarkMatter-0.6.2-macOS.dmg', browser_download_url: `${FALLBACK_ASSET_BASE}/DarkMatter-0.6.2-macOS.dmg`, size: 4693572 },
      { name: 'DarkMatter-0.6.2-macOS.zip', browser_download_url: `${FALLBACK_ASSET_BASE}/DarkMatter-0.6.2-macOS.zip`, size: 4052420 },
      { name: 'DarkMatter-0.6.2-macOS.sha256', browser_download_url: `${FALLBACK_ASSET_BASE}/DarkMatter-0.6.2-macOS.sha256`, size: 186 },
      { name: 'dmctl-0.6.2-linux-x86_64.tar.gz', browser_download_url: `${FALLBACK_ASSET_BASE}/dmctl-0.6.2-linux-x86_64.tar.gz`, size: 1479445 },
      { name: 'dmctl-0.6.2-windows-x86_64.zip', browser_download_url: `${FALLBACK_ASSET_BASE}/dmctl-0.6.2-windows-x86_64.zip`, size: 1331716 }
    ]
  };

  const state = {
    release: FALLBACK_RELEASE,
    releases: [FALLBACK_RELEASE],
    liveReleases: false,
    platform: 'other',
    themeSlug: 'matrix',
    themeMode: 'dark',
    preview: 'chat'
  };

  // MARK: - Utilities

  function escapeHTML(value) {
    return String(value ?? '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
  }

  function formatBytes(bytes) {
    const value = Number(bytes);
    if (!Number.isFinite(value) || value <= 0) return '';
    if (value >= 1024 * 1024) return `${(value / (1024 * 1024)).toFixed(1)} MB`;
    if (value >= 1024) return `${Math.round(value / 1024)} KB`;
    return `${value} B`;
  }

  function formatDate(value) {
    const date = new Date(value);
    if (Number.isNaN(date.getTime())) return '';
    return new Intl.DateTimeFormat('en', { year: 'numeric', month: 'short', day: 'numeric' }).format(date);
  }

  function assetFor(patterns) {
    const assets = state.release.assets || [];
    for (const pattern of patterns) {
      const match = assets.find((asset) => pattern.test(asset.name || ''));
      if (match) return match;
    }
    return null;
  }

  function fallbackAsset(pattern) {
    return (FALLBACK_RELEASE.assets || []).find((asset) => pattern.test(asset.name || '')) || null;
  }

  let toastTimer;
  function showToast(message) {
    const toast = $('#toast');
    if (!toast) return;
    toast.textContent = message;
    toast.classList.add('is-visible');
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => toast.classList.remove('is-visible'), 2200);
  }

  async function copyText(text) {
    if (!text) return;
    try {
      if (navigator.clipboard && window.isSecureContext) {
        await navigator.clipboard.writeText(text);
        return true;
      }
    } catch (_) {
      // Fall through to the legacy path.
    }
    const area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    let copied = false;
    try { copied = document.execCommand('copy'); } catch (_) { copied = false; }
    area.remove();
    return copied;
  }

  function setupCopyButtons() {
    $$('[data-copy-target]').forEach((button) => {
      button.addEventListener('click', async () => {
        const target = document.getElementById(button.dataset.copyTarget || '');
        const text = (target?.textContent || button.dataset.copyText || '').trim();
        if (!text) return;
        const copied = await copyText(text);
        if (copied) {
          showToast('Copied to clipboard');
          if (button.classList.contains('copy-btn')) {
            const previous = button.textContent;
            button.textContent = 'Copied!';
            window.setTimeout(() => { button.textContent = previous; }, 1600);
          }
        } else {
          if (target) {
        const selection = window.getSelection();
        const range = document.createRange();
        range.selectNodeContents(target);
        selection.removeAllRanges();
        selection.addRange(range);
      }
      showToast('Copy blocked by browser — command selected. Press ⌘C / Ctrl+C.');
        }
      });
    });
  }

  // MARK: - Theme (site appearance)

  function applySiteTheme(theme, persist = true) {
    const resolved = theme === 'light' ? 'light' : 'dark';
    root.dataset.theme = resolved;
    if (persist) {
      try { localStorage.setItem('dm-site-theme', resolved); } catch (_) {}
    }
    const toggle = $('#theme-toggle');
    if (toggle) {
      const next = resolved === 'dark' ? 'light' : 'dark';
      toggle.setAttribute('aria-label', `Switch to ${next} mode`);
      toggle.setAttribute('title', `Switch to ${next} mode`);
      toggle.setAttribute('aria-pressed', String(resolved === 'light'));
    }
  }

  function setupThemeToggle() {
    const toggle = $('#theme-toggle');
    applySiteTheme(root.dataset.theme || 'dark', false);
    toggle?.addEventListener('click', () => {
      applySiteTheme(root.dataset.theme === 'light' ? 'dark' : 'light');
    });
  }

  // MARK: - Header, mobile navigation, scroll progress, reveal

  function setupNavigation() {
    const header = $('#site-header');
    const nav = $('#primary-nav');
    const toggle = $('#nav-toggle');
    const progress = $('#scroll-progress-bar');

    const closeNav = () => {
      header?.classList.remove('nav-open');
      nav?.classList.remove('is-open');
      toggle?.setAttribute('aria-expanded', 'false');
    };

    toggle?.addEventListener('click', () => {
      const open = !header?.classList.contains('nav-open');
      header?.classList.toggle('nav-open', open);
      nav?.classList.toggle('is-open', open);
      toggle.setAttribute('aria-expanded', String(open));
    });

    nav?.addEventListener('click', (event) => {
      if (event.target.closest('a')) closeNav();
    });

    document.addEventListener('click', (event) => {
      if (!header?.classList.contains('nav-open')) return;
      if (!event.target.closest('.nav-wrap')) closeNav();
    });

    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape') closeNav();
    });

    let ticking = false;
    const onScroll = () => {
      if (ticking) return;
      ticking = true;
      window.requestAnimationFrame(() => {
        ticking = false;
        const y = window.scrollY || 0;
        header?.classList.toggle('is-scrolled', y > 8);
        const max = document.documentElement.scrollHeight - window.innerHeight;
        const ratio = max > 0 ? Math.min(1, Math.max(0, y / max)) : 0;
        if (progress) progress.style.transform = `scaleX(${ratio})`;
      });
    };
    window.addEventListener('scroll', onScroll, { passive: true });
    onScroll();
  }

  function setupReveal() {
    const selectors = '.reveal, .section-head, .bento-card, .install-card, .update-card, .theme-stage, .theme-card, .faq-list details, .cta-card, .preview-shell, .provider-strip, .ai-card, .ai-shot-card, .privacy-note';
    const elements = $$(selectors);
    if (!('IntersectionObserver' in window) || reduceMotionQuery.matches) {
      elements.forEach((element) => element.classList.add('reveal', 'is-visible'));
      return;
    }
    elements.forEach((element) => element.classList.add('reveal'));
    const observer = new IntersectionObserver((entries) => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        entry.target.classList.add('is-visible');
        observer.unobserve(entry.target);
      }
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
    elements.forEach((element) => observer.observe(element));
  }

  // MARK: - Starfield canvas

  function setupStarfield() {
    const canvas = $('#starfield');
    if (!(canvas instanceof HTMLCanvasElement)) return;
    const context = canvas.getContext('2d');
    if (!context) return;

    let width = 0;
    let height = 0;
    let dpr = 1;
    let stars = [];
    let animationFrame = 0;
    let running = false;
    let starsColor = '220, 225, 255';

    const readColor = () => {
      const computed = getComputedStyle(root).getPropertyValue('--star-color').trim();
      if (computed) starsColor = computed;
    };

    const createStars = () => {
      const count = Math.min(110, Math.max(36, Math.round((width * height) / 14000)));
      stars = Array.from({ length: count }, () => ({
        x: Math.random() * width,
        y: Math.random() * height,
        radius: 0.35 + Math.random() * 1.15,
        alpha: 0.15 + Math.random() * 0.55,
        speed: 0.02 + Math.random() * 0.08,
        phase: Math.random() * Math.PI * 2,
        drift: (Math.random() - 0.5) * 0.035
      }));
    };

    const resize = () => {
      const rect = canvas.getBoundingClientRect();
      width = Math.max(1, rect.width);
      height = Math.max(1, rect.height);
      dpr = Math.min(2, window.devicePixelRatio || 1);
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
      context.setTransform(dpr, 0, 0, dpr, 0, 0);
      createStars();
      readColor();
      draw(0);
    };

    const draw = (time) => {
      context.clearRect(0, 0, width, height);
      for (const star of stars) {
        if (!reduceMotionQuery.matches) {
          star.x += star.drift;
          star.y -= star.speed;
          if (star.y < -2) { star.y = height + 2; star.x = Math.random() * width; }
          if (star.x < -2) star.x = width + 2;
          if (star.x > width + 2) star.x = -2;
        }
        const twinkle = 0.65 + Math.sin(time * 0.0012 + star.phase) * 0.35;
        context.beginPath();
        context.arc(star.x, star.y, star.radius, 0, Math.PI * 2);
        context.fillStyle = `rgba(${starsColor}, ${(star.alpha * twinkle).toFixed(3)})`;
        context.fill();
      }
    };

    const loop = (time) => {
      if (!running) return;
      draw(time);
      animationFrame = window.requestAnimationFrame(loop);
    };

    const start = () => {
      if (running || reduceMotionQuery.matches || document.hidden) return;
      running = true;
      animationFrame = window.requestAnimationFrame(loop);
    };

    const stop = () => {
      running = false;
      window.cancelAnimationFrame(animationFrame);
    };

    resize();
    window.addEventListener('resize', resize, { passive: true });
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) stop(); else start();
    });
    new MutationObserver(() => { readColor(); draw(0); }).observe(root, { attributes: true, attributeFilter: ['data-theme'] });
    reduceMotionQuery.addEventListener?.('change', () => {
      if (reduceMotionQuery.matches) { stop(); draw(0); } else start();
    });
    start();
  }

  // MARK: - Preview tabs

  const PREVIEWS = {
    chat: {
      tab: 'tab-chat',
      title: 'Chat that keeps up',
      description: 'Native threads, richer emoji reactions, editing, markdown, drafts, AI message actions, and live WebSocket updates keep busy workspaces calm.',
      window: '# engineering — Dark Matter',
      image: 'screenshots/main-matrix.png',
      alt: 'Dark Matter chat view with the Matrix theme'
    },
    threads: {
      tab: 'tab-threads',
      title: 'Threads without losing context',
      description: 'Open any conversation in a focused side panel while the channel timeline stays visible beside it.',
      window: 'Thread — # engineering',
      image: 'screenshots/thread-view.png',
      alt: 'Dark Matter thread panel beside the main channel'
    },
    switcher: {
      tab: 'tab-switcher',
      title: 'Jump anywhere with ⌘K',
      description: 'Search people and channels at the same time. Press Enter on a person to open a DM and start typing immediately.',
      window: 'Quick switcher',
      image: 'screenshots/quick-switcher.png',
      alt: 'Dark Matter quick switcher showing people and channels'
    },
    settings: {
      tab: 'tab-settings',
      title: 'Settings that feel native',
      description: 'Eleven themes, appearance modes, notification keywords, messaging preferences, AI, integrations, privacy controls and accessibility in one place.',
      window: 'Settings — Profile',
      image: 'screenshots/settings-profile.png',
      alt: 'Dark Matter settings profile tab'
    },
    ai: {
      tab: 'tab-ai',
      title: 'AI that waits for you',
      description: 'Connect OpenRouter, OpenAI, Claude, OpenCode, Ollama, or any compatible endpoint. Keys stay in the macOS Keychain, context sharing is opt-in, and nothing is sent until you invoke an action.',
      window: 'Settings — AI',
      image: 'screenshots/settings-ai-preview.png',
      alt: 'Dark Matter AI settings showing the default provider, context sharing toggle, and OpenRouter provider card'
    },
    integrations: {
      tab: 'tab-integrations',
      title: 'Integrations on your terms',
      description: 'Connect GitHub, GitLab, Jira, or a custom REST service with your own credentials — stored in Keychain, tested from your Mac, and separate from Mattermost server plugins and apps.',
      window: 'Settings — Integrations',
      image: 'screenshots/settings-integrations-preview.png',
      alt: 'Dark Matter Integrations settings showing external connections and the GitHub client integration'
    },
    login: {
      tab: 'tab-login',
      title: 'Your server, your data',
      description: 'Connect straight to your existing Mattermost server. No proxy, no plugin, no forked backend — credentials stay on your Mac.',
      window: 'Sign in — Dark Matter',
      image: 'screenshots/login-dark.jpg',
      alt: 'Dark Matter sign-in screen with Gotham theme'
    }
  };

  function setupPreview() {
    const tabs = $$('.preview-tab');
    const image = $('#preview-image');
    const panel = $('#preview-panel');
    const trigger = $('#preview-lightbox-trigger');

    const select = (key, focusTab = false) => {
      const item = PREVIEWS[key];
      if (!item || !image) return;
      state.preview = key;
      image.src = item.image;
      image.alt = item.alt;
      const title = $('#preview-title');
      const description = $('#preview-description');
      const windowTitle = $('#preview-window-title');
      if (title) title.textContent = item.title;
      if (description) description.textContent = item.description;
      if (windowTitle) windowTitle.textContent = item.window;
      if (trigger) {
        trigger.dataset.lightboxSrc = item.image;
        trigger.dataset.lightboxAlt = item.alt;
      }
      tabs.forEach((tab) => {
        const active = tab.dataset.preview === key;
        tab.classList.toggle('is-active', active);
        tab.setAttribute('aria-selected', String(active));
        tab.tabIndex = active ? 0 : -1;
        if (active && focusTab) tab.focus();
      });
      if (panel) {
        panel.classList.remove('is-swapping');
        void panel.offsetWidth;
        panel.classList.add('is-swapping');
      }
    };

    tabs.forEach((tab, index) => {
      tab.addEventListener('click', () => select(tab.dataset.preview || 'chat'));
      tab.addEventListener('keydown', (event) => {
        let nextIndex = index;
        if (event.key === 'ArrowRight' || event.key === 'ArrowDown') nextIndex = (index + 1) % tabs.length;
        else if (event.key === 'ArrowLeft' || event.key === 'ArrowUp') nextIndex = (index - 1 + tabs.length) % tabs.length;
        else if (event.key === 'Home') nextIndex = 0;
        else if (event.key === 'End') nextIndex = tabs.length - 1;
        else return;
        event.preventDefault();
        select(tabs[nextIndex].dataset.preview || 'chat', true);
      });
    });

    select('chat');
  }

  // MARK: - Theme showcase

  const THEME_FALLBACK = [
    { slug: 'matrix', name: 'Matrix', group: 'Signature theme', blurb: 'Black background, phosphor green typography, and falling digital rain.', accent: '#00ff41' },
    { slug: 'imessage', name: 'iMessage', group: 'Signature theme', blurb: 'Clean bubbles, restrained motion, and Apple blue.', accent: '#0a6fd8' },
    { slug: 'one-piece', name: 'One Piece', group: 'Signature theme', blurb: 'Warm parchment, gold highlights, and open-sea waves.', accent: '#f2b84b' },
    { slug: 'demon-slayer', name: 'Demon Slayer', group: 'Signature theme', blurb: 'Washi-paper calm with flame accents and rising embers.', accent: '#ff6b4a' },
    { slug: 'solo-leveling', name: 'Solo Leveling', group: 'Signature theme', blurb: 'Abyss blue, monarch glow, and a rotating shadow portal.', accent: '#4d8dff' },
    { slug: 'sakura', name: 'Sakura', group: 'Signature theme', blurb: 'Soft pink bubbles, drifting petals, and a gentle glow.', accent: '#ff9cc9' },
    { slug: 'gotham', name: 'Gotham', group: 'Signature theme', blurb: 'Bat-signal noir, rain, fog, and a Gotham skyline.', accent: '#f2c230' },
    { slug: 'midnight', name: 'Midnight', group: 'Classic theme', blurb: 'Deep indigo calm with soft stars.', accent: '#7b86ff' },
    { slug: 'graphite', name: 'Graphite', group: 'Classic theme', blurb: 'Neutral charcoal for a distraction-free workspace.', accent: '#5b93ff' },
    { slug: 'amoled', name: 'AMOLED', group: 'Classic theme', blurb: 'True black for OLED displays, with a crisp sky accent.', accent: '#4cc2ff' },
    { slug: 'daylight', name: 'Daylight', group: 'Classic theme', blurb: 'Crisp sky light with gentle ocean waves.', accent: '#1f6fd8' }
  ];

  function setupThemes() {
    const grid = $('#theme-grid');
    const cards = $$('.theme-card');
    const stageImage = $('#theme-stage-image');
    const stageTrigger = $('#theme-stage-trigger');
    const stageName = $('#theme-stage-name');
    const stageGroup = $('#theme-stage-group');
    const stageBlurb = $('#theme-stage-blurb');
    const swatches = $('#theme-swatches');
    const modeButtons = $$('[data-theme-mode]');

    const themeFor = (slug) => {
      const card = cards.find((item) => item.dataset.themeSlug === slug);
      if (!card) return THEME_FALLBACK.find((item) => item.slug === slug) || THEME_FALLBACK[0];
      return {
        slug: card.dataset.themeSlug,
        name: card.dataset.themeName || slug,
        group: card.dataset.themeGroup || 'Theme',
        blurb: card.dataset.themeBlurb || '',
        accent: card.dataset.themeAccent || '#00ff41'
      };
    };

    const imageFor = (slug, mode) => `screenshots/themes/${slug}-${mode}.jpg`;

    const syncModeImages = () => {
      cards.forEach((card) => {
        const slug = card.dataset.themeSlug;
        const img = card.querySelector('img');
        if (img && slug) img.src = imageFor(slug, state.themeMode);
      });
    };

    const renderStage = () => {
      const theme = themeFor(state.themeSlug);
      const src = imageFor(theme.slug, state.themeMode);
      if (stageImage) {
        stageImage.src = src;
        stageImage.alt = `${theme.name} theme — ${state.themeMode} appearance`;
      }
      if (stageTrigger) {
        stageTrigger.dataset.lightboxSrc = src;
        stageTrigger.dataset.lightboxAlt = `${theme.name} theme — ${state.themeMode} appearance`;
      }
      if (stageName) stageName.textContent = theme.name;
      if (stageGroup) stageGroup.textContent = theme.group;
      if (stageBlurb) stageBlurb.textContent = theme.blurb;
      if (swatches) {
        swatches.innerHTML = `
          <span style="--swatch:${escapeHTML(theme.accent)}"></span>
          <span style="--swatch:${escapeHTML(theme.accent)}66"></span>
          <span style="--swatch:${state.themeMode === 'dark' ? '#0b1020' : '#ffffff'}"></span>
        `;
      }
      cards.forEach((card) => {
        const selected = card.dataset.themeSlug === state.themeSlug;
        card.setAttribute('aria-pressed', String(selected));
        card.classList.toggle('is-selected', selected);
      });
      modeButtons.forEach((button) => {
        const active = button.dataset.themeMode === state.themeMode;
        button.classList.toggle('is-active', active);
        button.setAttribute('aria-pressed', String(active));
      });
    };

    cards.forEach((card) => {
      card.addEventListener('click', () => {
        state.themeSlug = card.dataset.themeSlug || 'matrix';
        renderStage();
      });
      const slug = card.dataset.themeSlug;
      if (slug && !card.dataset.themeAccent) {
        const fallback = themeFor(slug);
        card.dataset.themeAccent = fallback.accent;
        card.dataset.themeName = fallback.name;
        card.dataset.themeGroup = fallback.group;
        card.dataset.themeBlurb = fallback.blurb;
      }
    });

    modeButtons.forEach((button) => {
      button.addEventListener('click', () => {
        state.themeMode = button.dataset.themeMode === 'light' ? 'light' : 'dark';
        syncModeImages();
        renderStage();
      });
    });

    if (grid && !cards.length) {
      // Defensive fallback if markup ever drops the pre-rendered cards.
      grid.innerHTML = '';
    }
    syncModeImages();
    renderStage();
  }

  function setupLightbox() {
    const dialog = $('#lightbox');
    const closeButton = $('#lightbox-close');
    const image = $('#lightbox-image');
    const caption = $('#lightbox-caption');
    if (!(dialog instanceof HTMLDialogElement) || !image) return;

    const open = (src, alt, trigger) => {
      if (!src) return;
      image.src = src;
      image.alt = alt || '';
      if (caption) caption.textContent = alt || '';
      if (typeof dialog.showModal === 'function') {
        try { dialog.showModal(); } catch (_) { dialog.setAttribute('open', ''); }
      } else {
        dialog.setAttribute('open', '');
      }
      document.body.classList.add('lightbox-open');
      closeButton?.focus();
    };

    const close = () => {
      if (dialog.open && typeof dialog.close === 'function') dialog.close();
      else dialog.removeAttribute('open');
      document.body.classList.remove('lightbox-open');
    };

    document.addEventListener('click', (event) => {
      const trigger = event.target.closest('[data-lightbox-src]');
      if (!trigger) return;
      event.preventDefault();
      open(trigger.dataset.lightboxSrc, trigger.dataset.lightboxAlt || '', trigger);
    });

    closeButton?.addEventListener('click', close);
    dialog.addEventListener('click', (event) => {
      if (event.target === dialog) close();
    });
    dialog.addEventListener('close', () => document.body.classList.remove('lightbox-open'));
    dialog.addEventListener('cancel', () => document.body.classList.remove('lightbox-open'));
  }

  // MARK: - Quick preview / FAQ / misc

  function setupDetails() {
    $$('.faq-list details').forEach((detail) => {
      detail.addEventListener('toggle', () => {
        if (!detail.open) return;
        $$('.faq-list details').forEach((other) => {
          if (other !== detail && other.open) other.open = false;
        });
      });
    });
  }

  function setupFooter() {
    const year = $('#year');
    if (year) year.textContent = String(new Date().getFullYear());
  }

  // MARK: - Releases (dynamic) + system detection

  function stableReleases(releases) {
    return (releases || []).filter((release) => release && !release.draft && !release.prerelease);
  }

  function renderInlineMarkdown(escaped) {
    let output = escaped
      .replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')
      .replace(/(^|[\s(])_([^_]+)_(?=[\s.,;:!?)]|$)/g, '$1<em>$2</em>')
      .replace(/`([^`]+)`/g, '<code>$1</code>');
    output = output.replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, '<a href="$2" target="_blank" rel="noopener noreferrer">$1</a>');
    output = output.replace(/(^|[^"=>])(https?:\/\/[^\s<]+)/g, '$1<a href="$2" target="_blank" rel="noopener noreferrer">$2</a>');
    return output;
  }

  function renderMarkdown(markdown) {
    const escaped = escapeHTML(markdown || '');
    const lines = escaped.split(/\r?\n/);
    const html = [];
    let inList = false;
    const closeList = () => {
      if (inList) { html.push('</ul>'); inList = false; }
    };
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line) { closeList(); continue; }
      if (/^###\s+/.test(line)) {
        closeList();
        html.push(`<h4>${renderInlineMarkdown(line.replace(/^###\s+/, ''))}</h4>`);
      } else if (/^##\s+/.test(line)) {
        closeList();
        html.push(`<h3>${renderInlineMarkdown(line.replace(/^##\s+/, ''))}</h3>`);
      } else if (/^#\s+/.test(line)) {
        closeList();
        html.push(`<h3>${renderInlineMarkdown(line.replace(/^#\s+/, ''))}</h3>`);
      } else if (/^[-*]\s+/.test(line)) {
        if (!inList) { html.push('<ul>'); inList = true; }
        html.push(`<li>${renderInlineMarkdown(line.replace(/^[-*]\s+/, ''))}</li>`);
      } else {
        closeList();
        html.push(`<p>${renderInlineMarkdown(line)}</p>`);
      }
    }
    closeList();
    return html.join('');
  }

  function renderReleaseList() {
    const list = $('#release-list');
    if (!list) return;
    const releases = stableReleases(state.releases).slice(0, 5);
    if (!releases.length) return;
    list.innerHTML = '';
    releases.forEach((release, index) => {
      const card = document.createElement('article');
      card.className = 'release-card reveal is-visible';
      const version = String(release.tag_name || release.name || '').replace(/^v/i, '') || 'Release';
      const href = release.html_url || `https://github.com/hamed-iam/darkmatter/releases/tag/${encodeURIComponent(release.tag_name || '')}`;
      const bodyHTML = renderMarkdown(release.body || '').trim();
      card.innerHTML = `
        <div class="release-head">
          <div class="release-title-group">
            <a class="release-version" href="${escapeHTML(href)}" target="_blank" rel="noopener noreferrer">v${escapeHTML(version)}</a>
            ${index === 0 && state.liveReleases ? '<span class="badge badge-live"><span class="pulse-dot"></span>Latest</span>' : ''}
          </div>
          <span class="release-date">${escapeHTML(formatDate(release.published_at))}</span>
        </div>
        ${bodyHTML ? `<div class="release-body">${bodyHTML}</div>` : ''}
        <a class="release-link" href="${escapeHTML(href)}" target="_blank" rel="noopener noreferrer">View release on GitHub <span aria-hidden="true">↗</span></a>
      `;
      list.appendChild(card);
    });
  }

  function setLink(id, href) {
    const link = document.getElementById(id);
    if (link && href) link.href = href;
  }

  function applyRelease(release) {
    state.release = release || FALLBACK_RELEASE;
    const version = String(state.release.tag_name || state.release.name || '0.6.2').replace(/^v/i, '');
    const versionLabel = `v${version}`;
    $$('[data-release-version]').forEach((element) => { element.textContent = versionLabel; });
    const heroVersion = $('#hero-version');
    if (heroVersion) heroVersion.textContent = versionLabel;
    const dateLabel = formatDate(state.release.published_at);
    $$('[data-release-date]').forEach((element) => { element.textContent = dateLabel; });

    const assets = {
      dmg: assetFor([/macOS\.dmg$/i]) || fallbackAsset(/macOS\.dmg$/i),
      zip: assetFor([/macOS\.zip$/i]) || fallbackAsset(/macOS\.zip$/i),
      linux: assetFor([/linux.*\.tar\.gz$/i, /linux.*\.zip$/i]) || fallbackAsset(/linux.*\.tar\.gz$/i),
      windows: assetFor([/windows.*\.zip$/i]) || fallbackAsset(/windows.*\.zip$/i),
      sha: assetFor([/macOS\.sha256$/i, /sha256$/i]) || fallbackAsset(/macOS\.sha256$/i)
    };

    setLink('download-dmg', assets.dmg?.browser_download_url);
    setLink('download-zip', assets.zip?.browser_download_url);
    setLink('download-linux', assets.linux?.browser_download_url);
    setLink('download-windows', assets.windows?.browser_download_url);
    setLink('download-sha', assets.sha?.browser_download_url);

    const assetSizeMap = {
      dmg: assets.dmg,
      zip: assets.zip,
      linux: assets.linux,
      windows: assets.windows
    };
    Object.entries(assetSizeMap).forEach(([key, asset]) => {
      const element = $(`.btn-meta[data-asset-size="${key}"]`);
      const label = formatBytes(asset?.size);
      if (element && label) element.textContent = label;
    });

    state.assets = assets;
    refreshSystemUI();
    renderReleaseList();
  }

  function detectPlatform() {
    const uaDataPlatform = navigator.userAgentData?.platform || '';
    const platform = `${uaDataPlatform} ${navigator.platform || ''} ${navigator.userAgent || ''}`;
    if (/mac/i.test(platform)) return 'mac';
    if (/win/i.test(platform)) return 'windows';
    if (/linux|x11/i.test(platform)) return 'linux';
    return 'other';
  }

  function refreshSystemUI() {
    const platform = state.platform;
    const assets = state.assets || {
      dmg: assetFor([/macOS\.dmg$/i]),
      linux: assetFor([/linux.*\.tar\.gz$/i]),
      windows: assetFor([/windows.*\.zip$/i])
    };
    const pill = $('#system-pill');
    const title = $('#system-callout-title');
    const detail = $('#system-callout-detail');
    const cta = $('#system-callout-cta');
    const hero = $('#hero-primary-download');
    const heroLabel = $('#hero-download-label');
    const footer = $('#footer-primary-download');

    let label = 'macOS';
    let pillText = 'macOS detected · native app';
    let ctaText = 'Download DMG';
    let ctaHref = assets.dmg?.browser_download_url || '#install';
    let titleText = "You're on macOS";
    let detailText = 'Download the native app for macOS 14 Sonoma or later.';

    if (platform === 'linux') {
      label = 'Linux';
      pillText = 'Linux detected · dmctl CLI available';
      ctaText = 'Download dmctl';
      ctaHref = assets.linux?.browser_download_url || '#install';
      titleText = "You're on Linux";
      detailText = 'The native app is macOS-only. Install the dmctl command-line client for Linux.';
    } else if (platform === 'windows') {
      label = 'Windows';
      pillText = 'Windows detected · dmctl CLI available';
      ctaText = 'Download dmctl';
      ctaHref = assets.windows?.browser_download_url || '#install';
      titleText = "You're on Windows";
      detailText = 'The native app is macOS-only. Install the dmctl command-line client for Windows.';
    } else if (platform === 'other') {
      label = 'your platform';
      pillText = 'Native app for macOS · CLI for Linux & Windows';
      ctaText = 'See downloads';
      ctaHref = '#install';
      titleText = 'Choose your platform';
      detailText = 'Dark Matter is a native macOS app, with the dmctl command-line client for Linux and Windows.';
    }

    if (pill) pill.textContent = pillText;
    if (title) title.textContent = titleText;
    if (detail) detail.textContent = detailText;
    if (cta) {
      cta.textContent = ctaText;
      cta.href = ctaHref;
    }
    if (heroLabel) heroLabel.textContent = `Download for ${label}`;
    if (hero) {
      hero.href = ctaHref;
      if (platform === 'other') hero.removeAttribute('download');
      else hero.setAttribute('download', '');
    }
    if (footer) {
      footer.href = ctaHref;
      if (platform === 'other') footer.removeAttribute('download');
      else footer.setAttribute('download', '');
    }
  }

  function setReleaseStatus(text, warning = false) {
    const status = $('#release-status');
    if (!status) return;
    const dot = status.querySelector('.status-dot');
    dot?.classList.toggle('is-warning', warning);
    const label = status.querySelector('span:last-child');
    if (label) label.textContent = text;
  }

  async function loadReleases() {
    const controller = new AbortController();
    const timeout = window.setTimeout(() => controller.abort(), 7000);
    try {
      const response = await fetch('https://api.github.com/repos/hamed-iam/darkmatter/releases?per_page=10', {
        headers: { Accept: 'application/vnd.github+json' },
        signal: controller.signal,
        cache: 'no-store'
      });
      window.clearTimeout(timeout);
      if (!response.ok) throw new Error(`GitHub API returned ${response.status}`);
      const payload = await response.json();
      const releases = stableReleases(Array.isArray(payload) ? payload : []);
      if (!releases.length) throw new Error('No stable releases found');
      state.releases = releases;
      state.liveReleases = true;
      applyRelease(releases[0]);
      setReleaseStatus('Latest stable release synced from GitHub Releases', false);
    } catch (_) {
      window.clearTimeout(timeout);
      state.releases = [FALLBACK_RELEASE];
      state.liveReleases = false;
      state.release = FALLBACK_RELEASE;
      applyRelease(FALLBACK_RELEASE);
      renderReleaseList();
      setReleaseStatus('Showing release details cached in the page — connect to GitHub for live updates', true);
    }
  }

  function setupReleases() {
    setReleaseStatus('Loading latest release from GitHub…', false);
    state.platform = detectPlatform();
    applyRelease(FALLBACK_RELEASE);
    loadReleases();
  }

  // MARK: - Boot

  function boot() {
    setupThemeToggle();
    setupNavigation();
    setupStarfield();
    setupPreview();
    setupThemes();
    setupLightbox();
    setupCopyButtons();
    setupDetails();
    setupFooter();
    setupReleases();
    setupReveal();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', boot, { once: true });
  } else {
    boot();
  }
})();
