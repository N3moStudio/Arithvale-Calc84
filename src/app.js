'use strict';
(() => {
  const $ = id => document.getElementById(id);
  const menu = document.querySelector('.nav-toggle');
  const navigation = $('navigation');
  const dialog = $('preview-dialog');
  document.documentElement.classList.add('js');

  // Navigation works on every page, even if the optional preview catalog fails.
  function closeMenu(restoreFocus = false) {
    if (!menu) return;
    menu.setAttribute('aria-expanded', 'false');
    navigation.classList.remove('open');
    if (restoreFocus) menu.focus();
  }
  menu?.addEventListener('click', () => {
    const open = menu.getAttribute('aria-expanded') !== 'true';
    menu.setAttribute('aria-expanded', String(open));
    navigation.classList.toggle('open', open);
  });
  navigation?.querySelectorAll('a').forEach(link => link.addEventListener('click', () => closeMenu()));
  document.addEventListener('keydown', event => {
    document.documentElement.classList.add('keyboard-input');
    if (event.key === 'Escape' && !dialog?.open && menu?.getAttribute('aria-expanded') === 'true') closeMenu(true);
  });
  document.addEventListener('pointerdown', () => document.documentElement.classList.remove('keyboard-input'), {passive:true});
  matchMedia('(min-width: 761px)').addEventListener('change', event => {
    if (event.matches) closeMenu();
  });
  document.addEventListener('click', e => {
    if (menu?.getAttribute('aria-expanded') === 'true' && !e.target.closest('.site-header')) closeMenu();
  });
  function showMissing(image) {
    if (image.classList.contains('unavailable')) return;
    image.classList.add('unavailable');
    const message = document.createElement('span');
    message.className = 'image-error';
    message.textContent = 'Screenshot unavailable. Reload to try again.';
    image.after(message);
  }
  document.querySelectorAll('img[src*="screenshots/"]').forEach(image => {
    image.addEventListener('error', () => showMissing(image));
    image.addEventListener('load', () => {
      if (image.classList.contains('unavailable')) {
        image.classList.remove('unavailable');
        if (image.nextElementSibling?.classList.contains('image-error')) image.nextElementSibling.remove();
      }
    });
    if (image.complete && !image.naturalWidth) showMissing(image);
  });

  // The native disclosure remains usable with JavaScript disabled.
  const photoPositions = new WeakMap();
  function closePhoto(viewer, returnToOpener = false) {
    const position = photoPositions.get(viewer);
    const returnScroll = position && Math.abs(scrollY - position.adjusted) < 2 ? position.original : scrollY;
    photoPositions.delete(viewer);
    viewer.open = false;
    if (returnToOpener) {
      viewer.querySelector('summary').focus({preventScroll:true});
      if (scrollY !== returnScroll) scrollTo({top:returnScroll,behavior:'instant'});
    }
  }
  const photos = Array.from(document.querySelectorAll('#experience .capture-photo'));
  function stepPhoto(viewer, step) {
    if (photos.length < 2) return;
    const current = viewer.classList.contains('hero-photo') ? Number(viewer.dataset.index || 0) : photos.indexOf(viewer);
    const next = photos[(current + step + photos.length) % photos.length];
    closePhoto(viewer);
    next.open = true;
    next.querySelector('summary').focus({preventScroll:true});
    next.scrollIntoView({block:'nearest',behavior:'instant'});
  }
  document.addEventListener('keydown', event => {
    if (dialog?.open || event.defaultPrevented) return;
    const viewer = document.querySelector('.photo-viewer[open]');
    if (!viewer) return;
    if (event.key === 'Escape') {
      closePhoto(viewer, viewer.contains(document.activeElement));
      return;
    }
    if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    if (!viewer.contains(document.activeElement) && document.activeElement !== document.body) return;
    event.preventDefault();
    stepPhoto(viewer, event.key === 'ArrowLeft' ? -1 : 1);
  });
  document.addEventListener('click', event => {
    const viewer = document.querySelector('.photo-viewer[open]');
    if (viewer && !viewer.contains(event.target)) closePhoto(viewer);
  });
  document.querySelectorAll('.photo-viewer').forEach(viewer => {
    const scroller = viewer.querySelector('.photo-scroll');
    const img = scroller.querySelector('img');
    const zoom = scroller.querySelector('.zoom');
    function changeZoom(large) {
      img.classList.toggle('zoomed', large);
      zoom.setAttribute('aria-pressed', String(large));
      zoom.textContent = large ? 'Fit' : 'Zoom';
      scroller.scrollLeft = large ? (scroller.scrollWidth - scroller.clientWidth) / 2 : 0;
      scroller.scrollTop = 0;
    }
    scroller.querySelectorAll('[data-step]').forEach(button => {
      button.addEventListener('click', event => {
        event.stopPropagation();
        stepPhoto(viewer, Number(button.dataset.step));
      });
    });
    zoom.addEventListener('click', () => changeZoom(!img.classList.contains('zoomed')));
    let start;
    scroller.addEventListener('touchstart', e => {
      start = e.touches.length === 1 ? e.touches[0] : null;
    }, {passive:true});
    scroller.addEventListener('touchend', e => {
      if (!start || img.classList.contains('zoomed')) return;
      const delta = e.changedTouches[0].clientX - start.clientX;
      if (Math.abs(delta) > 45 && Math.abs(delta) > 1.5 * Math.abs(e.changedTouches[0].clientY - start.clientY)) {
        stepPhoto(viewer, delta > 0 ? -1 : 1);
      }
      start = null;
    }, {passive:true});
    viewer.querySelector('summary').addEventListener('click', event => {
      if (!viewer.open) {
        if (viewer.classList.contains('hero-photo')) {
          const index = event.target.matches('.hero-library') ? 1 : 0;
          const original = photos[index].querySelector('.photo-scroll img');
          viewer.dataset.index = index;
          viewer.querySelector('.photo-bar > span').textContent = photos[index].querySelector('.photo-bar > span').textContent;
          scroller.setAttribute('aria-label', photos[index].querySelector('.photo-scroll').getAttribute('aria-label'));
          img.alt = original.alt;
          img.srcset = original.srcset;
          img.src = original.src;
        }
        return;
      }
      event.preventDefault();
      closePhoto(viewer, true);
    });
    viewer.addEventListener('toggle', () => {
      if (!viewer.open) {
        photoPositions.delete(viewer);
        return;
      }
      changeZoom(false);
      const close = viewer.querySelector('.photo-close').getBoundingClientRect();
      const top = window.visualViewport?.offsetTop ?? 0;
      const bottom = top + (window.visualViewport?.height ?? innerHeight);
      const offset = close.bottom > bottom - 8 ? close.bottom - bottom + 8 : Math.min(0, close.top - top - 8);
      if (offset) {
        const original = scrollY;
        scrollBy({top:offset,behavior:'instant'});
        photoPositions.set(viewer, {original, adjusted:scrollY});
      }
    });
  });

  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  const feedback = new Map();
  function settle(element, event) {
    if (!event || event.detail === 0 || reducedMotion.matches) return;
    const existing = feedback.get(element);
    const opacity = existing ? getComputedStyle(element).opacity : .86;
    existing?.cancel();
    const animation = element.animate([{opacity}, {opacity:1}], {duration:180,easing:'cubic-bezier(.23,1,.32,1)'});
    feedback.set(element, animation);
    animation.onfinish = () => feedback.delete(element);
  }
  const stage = $('keypad-stage');
  if (stage && window.Calc84Glass && location.protocol !== 'file:') {
    try {
      window.Calc84Glass.create(stage, {
        background: 'keypad.svg',
        rimWidth: 23,
        bend: 4,
        dispersion: 0.24,
        zoom: 1
      });
    } catch {
      // The photo uses its CSS background if the optional lens cannot start.
    }
  }
  reducedMotion.addEventListener('change', () => {
    if (reducedMotion.matches) {
      feedback.forEach(animation => animation.cancel());
      feedback.clear();
    }
  });
  const themes = Array.from(document.querySelectorAll('#themes [data-theme]'));
  // One live studio moves into the native dialog, preserving state and IDs.
  const catalogReady = themes.length > 0;
  if (catalogReady && typeof dialog?.showModal === 'function') {
    const studio = $('studio-body'), slot = $('studio-slot');
    const content = dialog.querySelector('.dialog-scroll');
    const close = $('close-preview');
    let previewTrigger, previousScroll = 0, dialogAnimation;
    document.querySelectorAll('[data-open-preview]').forEach(trigger => {
      trigger.addEventListener('click', event => {
        if (dialog.open || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
        previousScroll = scrollY;
        try { dialog.showModal(); }
        catch { return; }
        // The anchor keeps its inline fallback until the modal actually opens.
        event.preventDefault();
        previewTrigger = trigger;
        slot.style.minHeight = slot.offsetHeight + 'px';
        document.body.classList.add('preview-open');
        $('dialog-body').append(studio);
        content.scrollTop = 0;
        close.focus({preventScroll:true});
        if (!reducedMotion.matches && event.detail !== 0) {
          dialogAnimation = dialog.animate([{opacity:.92},{opacity:1}], {duration:140,easing:'ease-out'});
        }
      });
      trigger.setAttribute('aria-haspopup', 'dialog');
      trigger.hidden = false;
    });
    close.addEventListener('click', () => dialog.close());
    document.querySelector('.dialog-close-bottom').addEventListener('click', () => dialog.close());
    dialog.addEventListener('click', event => {
      if (event.target !== dialog) return;
      const r = dialog.getBoundingClientRect();
      if (event.clientX < r.left || event.clientX > r.right || event.clientY < r.top || event.clientY > r.bottom) dialog.close();
    });
    dialog.addEventListener('close', () => {
      dialogAnimation?.cancel(); slot.append(studio); slot.style.minHeight = '';
      document.body.classList.remove('preview-open');
      scrollTo({top:previousScroll,behavior:'instant'});
      (previewTrigger?.getClientRects().length ? previewTrigger : menu)?.focus({preventScroll:true});
    });
    reducedMotion.addEventListener('change', () => { if (reducedMotion.matches) dialogAnimation?.cancel(); });
  }

  const phone = $('phone');
  if (!phone) return;
  if (!catalogReady) {
    const status = $('studio-status');
    status.hidden = false;
    status.textContent = 'The preview could not load. Refresh to try again.';
    return;
  }
  const screens = Array.from(document.querySelectorAll('#studio-body [data-screen]'));
  const dark = $('glacier-mode').querySelector('input');
  let theme = themes[0], screen = screens[0];
  function paint(event) {
    const id = theme.dataset.theme;
    const label = theme.textContent.trim();
    const mode = id === 'glacier' ? (dark.checked ? 'dark' : 'light') : theme.dataset.mode;
    const key = id + '-' + mode + '-' + screen.dataset.screen;
    for (const button of themes) button.setAttribute('aria-pressed', String(button === theme));
    for (const button of screens) button.setAttribute('aria-pressed', String(button === screen));
    $('glacier-mode').hidden = id !== 'glacier';
    $('theme-name').textContent = label;
    $('icon-name').textContent = label + ' · ' + (mode === 'dark' ? 'Dark' : 'Light');
    $('preview-stage').style.setProperty('--theme-glow', theme.dataset.accent);
    $('studio-status').textContent = screen.textContent.trim() + ' in ' + label + '. ' +
      (id === 'glacier' ? 'Glacier follows your iPhone’s appearance.' :
        theme.dataset.colors + ' in a ' + mode + ' theme.' + (id === 'bloom' ? ' Bloom is the default.' : ''));
    phone.alt = screen.textContent.trim() + ' in ' + label + ', ' + mode + ' appearance';
    phone.src = 'screenshots/' + key + '.webp';
    settle(phone, event);
  }
  for (const button of themes) button.addEventListener('click', e => { theme = button; paint(e); });
  for (const button of screens) button.addEventListener('click', e => { screen = button; paint(e); });
  dark.addEventListener('change', paint);
  $('reset-preview').addEventListener('click', e => {
    theme = themes[0]; screen = screens[0]; dark.checked = true; paint(e);
  });
  paint();
  const tasks = document.querySelectorAll('[data-task]');
  for (const task of tasks) task.addEventListener('click', e => {
    for (const other of tasks) other.setAttribute('aria-pressed', String(task === other));
    const target = $('task-shot');
    target.src = task.dataset.task;
    target.alt = task.dataset.alt;
    settle(target, e);
  });
})();
