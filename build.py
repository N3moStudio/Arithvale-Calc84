"""Build the standalone Calc84 static site with Python 3.11+ (standard library)."""
from html import escape
from pathlib import Path
from string import Template
from argparse import ArgumentParser
import os
import re

ROOT = Path(__file__).resolve().parent
SRC, PUBLIC = ROOT / 'src', ROOT / 'public'
ORIGIN = 'https://calc84.onrender.com'

# The seven native themes and their fixed or system appearance in Calc84Theme.swift.
THEMES = [
    ('Glacier', 'dark', 'Mint and deep blue', '63E6CD 0B1626 152639'),
    ('Afterhours', 'dark', 'Ink and violet', 'D1B4FF 12101B 211D2F'),
    ('Porcelain', 'light', 'Chalk and graphite', '323B3F F6F5F2 FFFFFF'),
    ('Ion', 'dark', 'Citron and graphite', 'D7FF4F 10170D 20291C'),
    ('Ember', 'dark', 'Copper and charcoal', 'FF9C68 21150F 33231B'),
    ('Bloom', 'light', 'Petal pink and berry', 'A62E76 F8EFF3 FFF9FC'),
    ('Blueprint', 'light', 'Paper and cobalt', '2151C7 EDF2FF FFFFFF'),
]
SHOTS = {
    'calculator': ('Calculator', 'Run the numbers', 'Edit a calculation or bring back a result from History.', 'Calc84 showing 12 times 7 equals 84.'),
    'library': ('Library', 'Organize your library', 'Group photos, videos and documents into albums.', 'Library with 24 sample landscape illustrations.'),
    'import': ('Import', 'Add a file', 'Choose a document in Files and review it before adding it.', 'Import from Files with the Import button and an empty selection.'),
    'verify': ('Backup', 'Check a backup', 'Test a backup and its key without changing your library.', 'Check a Backup with a file chooser and an empty recovery field.'),
}
PAGES = {
    'index': ('Calc84 — Calculator and private library for iPhone', 'Use a scientific calculator and keep photos, videos and files in an encrypted library on your iPhone. Explore Calc84 and try all seven themes.'),
    'guide': ('Install Calc84 on iPhone', 'Sign and install a review copy of Calc84, set up a library and check your first backup.'),
    'privacy': ('Privacy — Calc84', 'How Calc84 handles your library, external backups and the website preview.'),
    'licenses': ('Licenses and credits — Calc84', 'Find the Calc84 source, license, component credits and font notices.'),
    '404': ('Page not found — Calc84', 'Return to the Calc84 website.'),
}


def icon(name):
    return f'<svg class="icon" aria-hidden="true"><use href="symbols.svg#{name}"/></svg>'


def template(name, **kwargs):
    return Template((SRC / f'{name}.html').read_text(encoding='utf-8')).substitute(
        arrow=icon('arrow'), play=icon('play'), **kwargs)


def screenshot(key):
    prefix = 'glacier-dark-' if key in ('calculator', 'library') else ''
    return 'screenshots/' + prefix + key + '.webp'


def image(key, css='', hero=False, enlarged=False):
    file = screenshot(key)
    size = '(max-width: 760px) 35vw, 265px' if hero else '190px'
    source = f'srcset="{file[:-5]}-small.webp 400w, {file} 800w" sizes="{size}"'
    if enlarged:
        source = f'srcset="{file} 800w, screenshots/{key}-full.webp 1206w" sizes="min(100vw, 480px)"'
    load = 'fetchpriority="high"' if hero else 'loading="lazy" decoding="async"'
    alt = SHOTS[key][3] if enlarged else ''
    return f'<img class="{css}" src="{file}" {source} width="1206" height="2622" {load} alt="{alt}">'


def viewer(key, hero=False):
    name, title, caption, alt = SHOTS[key]
    kind = 'hero-photo' if hero else 'capture-photo'
    control = 'hero-photo-toggle' if hero else 'capture-link'
    if hero:
        shots = image('library', 'hero-library', True) + image(key, 'hero-capture', True)
        action = f'<span class="photo-lens" data-glass>{icon("search")}<span class="sr-only">View the calculator and library screenshots</span></span>'
    else:
        shots = image(key)
        action = f'<span class="photo-open">{icon("search")} View photo<span class="sr-only"> of {name}</span></span>'
    details = f"""<details class="photo-viewer {kind}" name="product-photos">
        <summary class="photo-toggle {control}">
          {shots}
          {action}
          <span class="photo-bar"><span>{name}</span><span class="photo-close">{icon("close")} Close preview</span></span>
        </summary>
        <div class="photo-scroll" tabindex="0" role="region" aria-label="Enlarged {name} screenshot">
          <div class="photo-tools" role="group" aria-label="Screenshot controls">
            <button type="button" data-step="-1" aria-label="Previous screenshot">{icon("arrow")}</button>
            <button type="button" class="zoom" aria-pressed="false">Zoom</button>
            <button type="button" data-step="1" aria-label="Next screenshot">{icon("arrow")}</button>
          </div>
          {image(key, enlarged=True)}
        </div>
      </details>"""
    if hero:
        return f'<figure class="hero-figure" aria-label="Calculator and library screenshots"><div class="keypad-stage" id="keypad-stage">{details}</div></figure>'
    return f"""    <figure class="capture-tile {key}-tile">
      {details}
      <figcaption><h3>{title}</h3><p>{caption}</p></figcaption>
    </figure>"""


def theme_button(theme):
    name, mode, detail, inks = theme
    chips = ''.join(f'<i style="background:#{ink}"></i>' for ink in inks.split())
    return (f'<button type="button" data-theme="{name.lower()}" data-mode="{mode}" data-colors="{detail}" '
            f'data-accent="#{inks[:6]}" aria-pressed="{str(name == "Glacier").lower()}">'
            f'<span class="theme-chips" aria-hidden="true">{chips}</span>{name}</button>')


def page_url(key):
    return ORIGIN + '/' + ('' if key == 'index' else key + '.html')


def page(key, production=False):
    title, description = PAGES[key]
    main = key == 'index'
    if main:
        content = template('home', hero=viewer('calculator', True),
                           tiles='\n'.join(viewer(k) for k in SHOTS),
                           themes='\n'.join(theme_button(t) for t in THEMES))
    else:
        content = template(key)
    result = template('shell', title=escape(title), description=escape(description),
                    origin=ORIGIN, canonical=page_url(key),
                    robots='index,follow' if production and key != '404' else 'noindex,nofollow',
                    page_class='landing' if main else 'document-page' + (' error-page' if key=='404' else ''),
                    layout='' if main else ' class="shell"', content=content,
                    home='' if main else 'index.html', dialog=template('dialog') if main else '',
                    glass='<script defer src="liquid-glass.js"></script>' if main else '')
    # Keep sprite references local even in an unzipped file:// preview.
    sprite = (SRC / 'symbols.svg').read_text(encoding='utf-8').strip().replace(
        '<svg ', '<svg aria-hidden="true" width="0" height="0" style="position:absolute" ', 1)
    result = result.replace('symbols.svg#', '#').replace('<header class="site-header', sprite + '\n<header class="site-header', 1)
    if key == '404':
        # A nested bad URL still needs the root assets and local skip link.
        result = re.sub(r'(href|src)="(?![#/]|https:)', r'\1="/', result)
    return result


def build(production=False):
    if production and os.environ.get('RENDER') == 'true':
        if os.environ.get('RENDER_EXTERNAL_URL', '').rstrip('/') != ORIGIN:
            raise ValueError('Render assigned an unexpected URL. Check the service before publishing.')
        if os.environ.get('IS_PULL_REQUEST') == 'true':
            raise ValueError('Production builds are disabled for pull requests.')
    files = {k+'.html': page(k, production).encode() for k in PAGES}
    if production:
        files['robots.txt'] = f'User-agent: *\nAllow: /\nSitemap: {ORIGIN}/sitemap.xml\n'.encode()
        locations = ''.join(f'  <url><loc>{page_url(k)}</loc></url>\n' for k in PAGES if k != '404')
        files['sitemap.xml'] = ('<?xml version="1.0" encoding="UTF-8"?>\n'
                                '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
                                + locations + '</urlset>\n').encode()
    else:
        files['robots.txt'] = b'User-agent: *\nDisallow: /\n'
        (PUBLIC / 'sitemap.xml').unlink(missing_ok=True)
    names = ['icon.png', 'styles.css', 'app.js', 'liquid-glass.js', 'keypad.svg',
             'calc84-social.png', 'fonts/manrope.ttf', 'fonts/sora.ttf', 'fonts/manrope-OFL.txt', 'fonts/sora-OFL.txt']
    paths = [f'screenshots/{name.lower()}-{mode}-{screen}.webp'
             for name, mode, *_ in THEMES + [('Glacier','light')] for screen in ('calculator','library')]
    for key in SHOTS:
        paths.extend((screenshot(key), screenshot(key)[:-5]+'-small.webp', f'screenshots/{key}-full.webp'))
    for name in names + paths:
        files[name] = (SRC / name).read_bytes()
    for name, data in files.items():
        if not data or (name.endswith(('.html','.js','.svg','.css','.txt')) and
                        re.search(rb'elsepin|arithen|arithvale|writhen|kept\b|calc[ -]84\b', data, re.I)):
            raise ValueError('Missing contents or outdated branding in ' + name)
    extras = {p.relative_to(PUBLIC).as_posix() for p in PUBLIC.rglob('*') if p.is_file()} - files.keys()
    if extras:
        raise ValueError(f'Unexpected files in publish directory: {sorted(extras)}')
    for name, data in files.items():
        dest = PUBLIC / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    print('Validated and exported',len(files),'files to',PUBLIC)


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--production', action='store_true', help='Enable indexing for the public pages')
    build(parser.parse_args().production)
