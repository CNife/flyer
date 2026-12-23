# @cnife/flyer

Publish HTML to a shareable URL. Defaults to a 1-hour page; optional password, permanent pages, and terminal QR code.

```bash
npx -y @cnife/flyer@latest publish report.html
npm install -g @cnife/flyer
```

The package is a small launcher. On first run it downloads the matching `flyer` binary from [GitHub Releases](https://github.com/CNife/flyer/releases), verifies `checksums.txt`, and caches it under `~/.cache/flyer/` (or `%LOCALAPPDATA%\flyer\cache` on Windows). Set `FLYER_CACHE_DIR` to override; set `FLYER_RELEASE_BASE` only for mirrors or testing.

## Usage

```bash
flyer publish report.html
flyer publish report.html --ttl 24h
flyer publish report.html --permanent
flyer publish report.html --password secret
flyer publish report.html --slug weekly-report
cat report.html | flyer publish -
flyer update <url-or-slug> report.html
flyer update <url-or-slug> report.html --ttl 24h
```

`stdout` is only the URL; metadata and the QR code go to `stderr`. Use `--no-qr` in scripts and `--json` for structured output.

`--slug` assigns a custom 3-64 character link slug (letters, digits, `-`, `_`; starting and ending with a letter or digit). `health`, `api`, and `admin` are reserved (case-insensitive); an active Page with the same slug conflicts. Omitted, a random 8-character slug is generated.

`update` replaces the HTML at the same URL; the slug and link do not change. Omitted metadata keeps its current value.

Connect to a server:

```bash
flyer config set server https://flyer.example.com
flyer config set key fly_...
```

Server setup, API, and source: <https://github.com/CNife/flyer>.

MIT licensed.
