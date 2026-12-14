"""Render a static download index from the same catalogue used by other sites."""
from html import escape
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin


class VersionBar(HTMLParser):
    """Reuse a host site's version navigation, resolving its relative links."""

    def __init__(self, source_url):
        super().__init__(convert_charrefs=False)
        self.source_url = source_url
        self.parts = []
        self.active = self.complete = False

    def handle_starttag(self, tag, attrs):
        if not self.active:
            if self.complete or tag != 'p' or 'wrkLst' not in dict(attrs).get('class', '').split():
                return
            self.active = True
        if tag == 'a':
            attrs = [(key, urljoin(self.source_url, value) if key == 'href' else value)
                     for key, value in attrs]
            attributes = ''.join(f' {key}="{escape(value, quote=True)}"' if value is not None
                                 else f' {key}' for key, value in attrs)
            self.parts.append(f'<a{attributes}>')
        else:
            self.parts.append(self.get_starttag_text())

    def handle_endtag(self, tag):
        if self.active:
            self.parts.append(f'</{tag}>')
            if tag == 'p':
                self.active, self.complete = False, True

    def handle_data(self, text):
        if self.active:
            self.parts.append(text)

    def handle_entityref(self, name):
        self.handle_data(f'&{name};')

    def handle_charref(self, name):
        self.handle_data(f'&#{name};')


def version_bar(settings):
    config = settings.get('version_bar')
    if not config:
        return ''
    parser = VersionBar(config['source_url'])
    parser.feed(Path(config['source_file']).read_text(encoding='utf-8'))
    if not parser.complete:
        raise ValueError(f'No complete version bar found in {config["source_file"]}')
    return '<nav class="header" aria-label="Bible versions">' + ''.join(parser.parts) + '</nav>'


def download_page(catalogue, settings):
    esc = lambda value: escape(str(value), quote=True)
    def table(entries, caption, edition):
        rows = []
        for entry in entries:
            title = f'{entry["title"]} ({entry["id"]})' if entry['kind'] == 'book' else entry['title']
            cells = []
            for medium, label in [('print', 'Print'), ('screen', 'Online')]:
                links = []
                for file in entry['files']:
                    if file['medium'] != medium:
                        continue
                    links.append(f'<div class="pdf-choice"><a href="{esc(file["url"])}" aria-label="{esc(title)} — {esc(edition)} — {label} {esc(file["paper_size"])} PDF">'
                                 f'{esc(file["paper_size"])} PDF</a><small>{file["bytes"] / 1048576:.1f} MB · {file["pages"]:,} pages</small></div>')
                cells.append('<td><div class="file-options">' + ''.join(links) + '</div></td>')
            rows.append(f'<tr><th scope="row">{esc(title)}</th>{"".join(cells)}</tr>')
        return f'<div class="table-wrap"><table><caption>{esc(caption)}</caption><thead><tr><th scope="col">Title</th><th scope="col">Print</th><th scope="col">Online</th></tr></thead><tbody>{"".join(rows)}</tbody></table></div>'
    sections = []
    for edition in catalogue['editions']:
        entries = edition['entries']
        label = edition['label']
        sections.append(f'<section id="{esc(edition["id"])}"><h2>{esc(label)} ({esc(edition["id"])})</h2>')
        sections.append(table([e for e in entries if e['kind'] == 'collection'], 'Complete collections', label))
        sections.append('<h3>Browse by book</h3>')
        for group in catalogue['groups']:
            books = [e for e in entries if e['kind'] == 'book' and e['group'] == group['id']]
            sections.append(f'<details><summary>{esc(group["title"])} ({len(books)} books)</summary>'
                            + table(books, group['title'], label) + '</details>')
        sections.append('</section>')
    shortcuts = ' · '.join(f'<a href="#{esc(e["id"])}">{esc(e["label"])}</a>' for e in catalogue['editions'])
    navigation = '  '.join(f'<a href="{esc(link["url"])}">{esc(link["label"])}</a>'
                           for link in settings.get('navigation', []))
    styles = '\n'.join(f'<link rel="stylesheet" href="{esc(url)}">' for url in settings.get('stylesheets', []))
    script = f'<script src="{esc(settings["script"])}"></script>' if settings.get('script') else ''
    logo = (f'<a href="{esc(settings["logo_href"])}"><img class="download-logo" src="{esc(settings["logo_url"])}" '
            f'alt="{esc(catalogue["title"])}"></a>') if settings.get('logo_url') else ''
    intro = ''.join(f'<p>{esc(p)}</p>' for p in settings.get('introduction', []))
    title = settings.get('title', catalogue['title'] + ' — Downloads')
    return f'''<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{esc(title)}</title>{styles}{script}
<style>
main.downloads {{ max-width: 76rem; margin: 2rem auto; padding: 0 1rem 3rem; }}
.downloads p {{ line-height: 1.55; }}
.download-logo {{ display:block; width: min(20rem,75%); margin: 1.5rem auto; }}
.table-wrap {{ overflow-x:auto; }}
.downloads table {{ border-collapse:collapse; width:100%; margin:1rem 0; }}
.downloads caption {{ text-align:left; font-size:1.3rem; font-weight:bold; padding:1rem 0; }}
.downloads th,.downloads td {{ text-align:left; vertical-align:top; padding:.7rem .5rem; border-bottom:1px solid #87949c; }}
.downloads th:first-child {{ width:34%; }}
.downloads tbody th {{ font-weight:normal; }}
.downloads td small {{ display:block; margin-top:.2rem; }}
.file-options {{ display:flex; flex-wrap:wrap; gap:.6rem 1.3rem; }}
.pdf-choice {{ margin-bottom:.3rem; }}
.downloads section {{ margin-top:2.5rem; }}
.downloads details {{ margin:1rem 0; }}
.downloads summary {{ cursor:pointer; font-weight:bold; padding:.5rem 0; }}
</style></head><body class="container" data-page-type="downloads">
<div class="topLine"><p class="site">{navigation}  <span aria-current="page" data-site-downloads>Downloads</span></p>
<div class="themeControls"><button type="button" id="settingsButton" class="themeSettings" aria-haspopup="dialog" aria-expanded="false" aria-controls="obdSettingsPanel">Settings</button></div></div>
{version_bar(settings)}
<main class="downloads" id="Top">{logo}<h1>{esc(title)}</h1>{intro}
<p>Translation draft {esc(catalogue.get('draft_version') or 'in progress')}.</p><nav aria-label="PDF editions">{shortcuts}</nav>
{''.join(sections)}</main></body></html>
'''
