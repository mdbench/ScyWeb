#!/bin/sh
set -eu

# Directory where this script lives (POSIX-compatible)
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# Root directory one folder up from the script's current location
ROOT_DIR=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)

BASE_URL="https://demos.matthewbenchimol.com/ScyWeb"
README_OUT="$SCRIPT_DIR/README.md"
HTML_OUT="$SCRIPT_DIR/index.html"

TMP_HTML=$(mktemp)
TMP_MD=$(mktemp)
TMP_LIC=$(mktemp)
trap 'rm -f "$TMP_HTML" "$TMP_MD" "$TMP_LIC"' EXIT

# Collect all .html files under ROOT_DIR (relative to ROOT_DIR)
(
  cd "$ROOT_DIR" && find . -type f -iname "*.html" \
    ! -path "./.git/*" \
    ! -path "./node_modules/*" \
    | sed 's|^\./||' \
    | LC_ALL=C sort
) > "$TMP_HTML"

# Collect all README.md files under ROOT_DIR (relative to ROOT_DIR)
(
  cd "$ROOT_DIR" && find . -type f -iname "readme.md" \
    ! -path "./.git/*" \
    ! -path "./node_modules/*" \
    | sed 's|^\./||' \
    | LC_ALL=C sort
) > "$TMP_MD"

# Collect LICENSE / COPYING / NOTICE files under ROOT_DIR (relative to ROOT_DIR)
(
  cd "$ROOT_DIR" && find . -type f \( -iname "license*" -o -iname "copying*" -o -iname "notice*" \) \
    ! -path "./.git/*" \
    ! -path "./node_modules/*" \
    | sed 's|^\./||' \
    | LC_ALL=C sort
) > "$TMP_LIC"

# Helper to escape special characters for HTML
html_escape() {
  printf '%s' "$1" | sed 's/&/\&amp;/g; s/"/\&quot;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

# 1. Write README.md in SCRIPT_DIR with HTML demo URLs
{
  printf '# ScyWeb HTML Demos\n\n'
  while IFS= read -r rel_path; do
    [ -z "$rel_path" ] && continue
    [ "$ROOT_DIR/$rel_path" = "$HTML_OUT" ] && continue
    printf -- '- %s/%s\n' "$BASE_URL" "$rel_path"
  done < "$TMP_HTML"
} > "$README_OUT"

# 2. Generate index.html with true black base, violet/purple accent, 3 tabs, and live search
{
  cat <<'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>ScyWeb — Demos, READMEs &amp; Licenses</title>
<style>
  :root {
    --bg: #000000;
    --surface: #0b0b0f;
    --card: #111116;
    --card-hover: #171422;
    --border: #23202e;
    --accent: #7c3aed;
    --accent-bright: #9333ea;
    --accent-soft: rgba(124, 58, 237, 0.16);
    --text: #f3f2f7;
    --muted: #9d99ad;
  }
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    background: var(--bg);
    color: var(--text);
    font-family: system-ui, -apple-system, 'Segoe UI', sans-serif;
    min-height: 100vh;
    padding: 28px 20px;
  }
  .container {
    max-width: 1180px;
    margin: 0 auto;
  }
  header {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 10px;
    padding: 20px 22px;
    margin-bottom: 18px;
  }
  header h1 {
    font-size: 1.55rem;
    color: #ffffff;
    margin-bottom: 5px;
    letter-spacing: 0.2px;
  }
  header h1 span {
    color: var(--accent-bright);
  }
  header p {
    color: var(--muted);
    font-size: 0.9rem;
  }
  .toolbar {
    display: flex;
    flex-wrap: wrap;
    gap: 12px;
    align-items: center;
    justify-content: space-between;
    margin-bottom: 18px;
  }
  .tabs {
    display: flex;
    flex-wrap: wrap;
    gap: 8px;
  }
  .tab-btn {
    background: var(--surface);
    border: 1px solid var(--border);
    color: var(--muted);
    padding: 9px 16px;
    border-radius: 8px;
    font-size: 0.88rem;
    font-weight: 700;
    cursor: pointer;
    transition: all 0.14s ease;
  }
  .tab-btn:hover {
    border-color: var(--accent);
    color: #ffffff;
  }
  .tab-btn.active {
    background: var(--accent-soft);
    border-color: var(--accent);
    color: #ffffff;
  }
  .search-wrap {
    flex: 1;
    min-width: 240px;
    max-width: 440px;
  }
  .search-input {
    width: 100%;
    background: var(--surface);
    border: 1px solid var(--border);
    color: var(--text);
    padding: 10px 14px;
    border-radius: 8px;
    font-size: 0.9rem;
    outline: none;
    transition: border-color 0.14s ease;
  }
  .search-input::placeholder {
    color: #777388;
  }
  .search-input:focus {
    border-color: var(--accent);
  }
  .count-bar {
    font-size: 0.8rem;
    color: var(--muted);
    margin-bottom: 14px;
    font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(275px, 1fr));
    gap: 16px;
  }
  .card {
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    background: var(--card);
    border: 1px solid var(--border);
    border-radius: 10px;
    padding: 16px;
    text-decoration: none;
    color: var(--text);
    transition: transform 0.14s ease, border-color 0.14s ease, background 0.14s ease;
  }
  .card:hover {
    transform: translateY(-2px);
    border-color: var(--accent);
    background: var(--card-hover);
  }
  .badge {
    display: inline-block;
    font-size: 0.68rem;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.5px;
    padding: 2px 8px;
    border-radius: 999px;
    background: var(--accent-soft);
    border: 1px solid rgba(124, 58, 237, 0.45);
    color: #c4b5fd;
    margin-bottom: 8px;
    width: fit-content;
  }
  .title {
    font-size: 1rem;
    font-weight: 700;
    color: #ffffff;
    margin-bottom: 6px;
    word-break: break-word;
  }
  .path {
    font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    font-size: 0.78rem;
    color: #a78bfa;
    margin-bottom: 10px;
    word-break: break-all;
  }
  .url {
    font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace;
    font-size: 0.73rem;
    color: var(--muted);
    word-break: break-all;
  }
  .hidden {
    display: none !important;
  }
  .empty-state {
    background: var(--surface);
    border: 1px dashed var(--border);
    border-radius: 10px;
    padding: 28px;
    text-align: center;
    color: var(--muted);
    margin-top: 8px;
  }
</style>
</head>
<body>
  <div class="container">
    <header>
      <h1>Scy<span>Web</span> Index</h1>
      <p>Browse HTML Demos, README.md files, and License files. Filter live by keyword and open any item in a new tab.</p>
    </header>

    <div class="toolbar">
      <div class="tabs" role="tablist">
        <button type="button" class="tab-btn active" id="tabDemos" data-tab="demos">HTML Demos</button>
        <button type="button" class="tab-btn" id="tabReadmes" data-tab="readmes">READMEs</button>
        <button type="button" class="tab-btn" id="tabLicenses" data-tab="licenses">License</button>
      </div>
      <div class="search-wrap">
        <input type="search" id="searchInput" class="search-input" placeholder="Search active tab by name, path, or URL..." autocomplete="off">
      </div>
    </div>

    <div class="count-bar" id="countBar">Showing 0 items</div>

    <main class="grid" id="demosGrid">
EOF

  while IFS= read -r rel_path; do
    [ -z "$rel_path" ] && continue
    [ "$ROOT_DIR/$rel_path" = "$HTML_OUT" ] && continue
    full_url="$BASE_URL/$rel_path"
    base_name=$(basename "$rel_path")
    title_clean=${base_name%.html}
    title_clean=${title_clean%.htm}

    esc_url=$(html_escape "$full_url")
    esc_path=$(html_escape "$rel_path")
    esc_title=$(html_escape "$title_clean")
    search_blob=$(printf '%s %s %s' "$title_clean" "$rel_path" "$full_url" | tr '[:upper:]' '[:lower:]')
    esc_search=$(html_escape "$search_blob")

    printf '      <a class="card demo-card" data-search="%s" href="%s" target="_blank" rel="noopener noreferrer">\n' "$esc_search" "$esc_url"
    printf '        <div>\n'
    printf '          <span class="badge">HTML Demo</span>\n'
    printf '          <div class="title">%s</div>\n' "$esc_title"
    printf '          <div class="path">%s</div>\n' "$esc_path"
    printf '        </div>\n'
    printf '        <div class="url">%s</div>\n' "$esc_url"
    printf '      </a>\n'
  done < "$TMP_HTML"

  cat <<'EOF'
    </main>

    <main class="grid hidden" id="readmesGrid">
EOF

  while IFS= read -r rel_path; do
    [ -z "$rel_path" ] && continue
    [ "$ROOT_DIR/$rel_path" = "$README_OUT" ] && continue
    full_url="$BASE_URL/$rel_path"
    dir_part=$(dirname "$rel_path")
    if [ "$dir_part" = "." ]; then
      display_title="Root README.md"
    else
      display_title="$dir_part / README.md"
    fi

    esc_url=$(html_escape "$full_url")
    esc_path=$(html_escape "$rel_path")
    esc_title=$(html_escape "$display_title")
    search_blob=$(printf '%s %s %s' "$display_title" "$rel_path" "$full_url" | tr '[:upper:]' '[:lower:]')
    esc_search=$(html_escape "$search_blob")

    printf '      <a class="card readme-card" data-search="%s" href="%s" target="_blank" rel="noopener noreferrer">\n' "$esc_search" "$esc_url"
    printf '        <div>\n'
    printf '          <span class="badge">README.md</span>\n'
    printf '          <div class="title">%s</div>\n' "$esc_title"
    printf '          <div class="path">%s</div>\n' "$esc_path"
    printf '        </div>\n'
    printf '        <div class="url">%s</div>\n' "$esc_url"
    printf '      </a>\n'
  done < "$TMP_MD"

  cat <<'EOF'
    </main>

    <main class="grid hidden" id="licensesGrid">
EOF

  while IFS= read -r rel_path; do
    [ -z "$rel_path" ] && continue
    full_url="$BASE_URL/$rel_path"
    dir_part=$(dirname "$rel_path")
    if [ "$dir_part" = "." ]; then
      display_title="Root $(basename "$rel_path")"
    else
      display_title="$dir_part / $(basename "$rel_path")"
    fi

    esc_url=$(html_escape "$full_url")
    esc_path=$(html_escape "$rel_path")
    esc_title=$(html_escape "$display_title")
    search_blob=$(printf '%s %s %s' "$display_title" "$rel_path" "$full_url" | tr '[:upper:]' '[:lower:]')
    esc_search=$(html_escape "$search_blob")

    printf '      <a class="card license-card" data-search="%s" href="%s" target="_blank" rel="noopener noreferrer">\n' "$esc_search" "$esc_url"
    printf '        <div>\n'
    printf '          <span class="badge">License</span>\n'
    printf '          <div class="title">%s</div>\n' "$esc_title"
    printf '          <div class="path">%s</div>\n' "$esc_path"
    printf '        </div>\n'
    printf '        <div class="url">%s</div>\n' "$esc_url"
    printf '      </a>\n'
  done < "$TMP_LIC"

  cat <<'EOF'
    </main>

    <div class="empty-state hidden" id="emptyState">No matching items in this tab.</div>
  </div>

<script>
(function() {
  var activeTab = 'demos';
  var tabs = {
    demos: { btn: document.getElementById('tabDemos'), grid: document.getElementById('demosGrid'), label: 'HTML demos' },
    readmes: { btn: document.getElementById('tabReadmes'), grid: document.getElementById('readmesGrid'), label: 'READMEs' },
    licenses: { btn: document.getElementById('tabLicenses'), grid: document.getElementById('licensesGrid'), label: 'licenses' }
  };
  var searchInput = document.getElementById('searchInput');
  var countBar = document.getElementById('countBar');
  var emptyState = document.getElementById('emptyState');

  function applyFilter() {
    var q = (searchInput.value || '').trim().toLowerCase();
    var current = tabs[activeTab];
    var cards = current.grid.querySelectorAll('.card');
    var visible = 0;

    cards.forEach(function(card) {
      var hay = card.getAttribute('data-search') || '';
      var match = !q || hay.indexOf(q) !== -1;
      card.classList.toggle('hidden', !match);
      if (match) visible++;
    });

    Object.keys(tabs).forEach(function(key) {
      var isCurrent = key === activeTab;
      tabs[key].btn.classList.toggle('active', isCurrent);
      tabs[key].grid.classList.toggle('hidden', !isCurrent);
    });

    countBar.textContent = 'Showing ' + visible + ' of ' + cards.length + ' ' + current.label + (q ? ' matching "' + searchInput.value.trim() + '"' : '');
    emptyState.classList.toggle('hidden', visible > 0);
  }

  Object.keys(tabs).forEach(function(key) {
    tabs[key].btn.addEventListener('click', function() {
      activeTab = key;
      applyFilter();
    });
  });

  searchInput.addEventListener('input', applyFilter);
  applyFilter();
})();
</script>
</body>
</html>
EOF
} > "$HTML_OUT"

printf 'Updated: %s\n' "$README_OUT"
printf 'Updated: %s\n' "$HTML_OUT"