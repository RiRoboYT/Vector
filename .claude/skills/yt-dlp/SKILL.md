---
name: yt-dlp
description: Download video or audio from YouTube and 1000+ other sites with yt-dlp, and inspect formats, metadata, subtitles, thumbnails and playlists. Use when the user gives a video/audio URL and wants to download it, extract audio (mp3/m4a), grab subtitles or a transcript, list available formats/qualities, cut a section, or fetch metadata (title, duration, uploader) without downloading.
---

# yt-dlp

Command-line downloader for YouTube and many other sites (https://github.com/yt-dlp/yt-dlp).

## Setup (run once per session if missing)

```bash
command -v yt-dlp >/dev/null || pip install -U "yt-dlp[default]"
```

YouTube needs a JavaScript runtime. yt-dlp only looks for `deno` by default, so if `node` is installed add `--js-runtimes node` to YouTube commands. Without one you get a warning and some formats may be missing.

`ffmpeg` is needed for merging video+audio, audio extraction and section cutting; check with `command -v ffmpeg`.

Only download content the user has the right to download. Respect site terms and copyright; do not help bypass DRM.

## Ground rules

- Put downloads in a dedicated output directory, e.g. `-P ./downloads`, never in the repo root.
- Use a safe filename template: `-o "%(title).80B [%(id)s].%(ext)s"`.
- For a single video from a URL with `&list=...`, add `--no-playlist` unless the user wants the playlist.
- Inspect before big downloads: `--simulate`, `-F`, or `--print`.
- If a site errors with an extractor failure, first `pip install -U yt-dlp` and retry — sites change often.

## Common recipes

Metadata only (no download):
```bash
yt-dlp --skip-download --print "%(title)s | %(duration_string)s | %(uploader)s | %(upload_date)s" URL
yt-dlp -J --skip-download URL > info.json          # full JSON
```

List formats:
```bash
yt-dlp -F URL
```

Best quality video (merged to mp4):
```bash
yt-dlp -f "bv*+ba/b" --merge-output-format mp4 -P downloads -o "%(title).80B [%(id)s].%(ext)s" URL
```

Capped resolution (e.g. 1080p):
```bash
yt-dlp -f "bv*[height<=1080]+ba/b[height<=1080]" --merge-output-format mp4 -P downloads URL
```

Audio only:
```bash
yt-dlp -x --audio-format mp3 --audio-quality 0 -P downloads URL   # or m4a / opus / wav
```

Subtitles / transcript (no video):
```bash
yt-dlp --skip-download --write-subs --write-auto-subs --sub-langs "en.*" --convert-subs srt -P downloads URL
```

Cut a section (needs ffmpeg):
```bash
yt-dlp --download-sections "*00:01:30-00:02:45" --force-keyframes-at-cuts -P downloads URL
```

Thumbnail and embedded metadata:
```bash
yt-dlp --write-thumbnail --embed-thumbnail --embed-metadata -P downloads URL
```

Playlist / channel:
```bash
yt-dlp --flat-playlist --print "%(playlist_index)s %(id)s %(title)s" URL     # list only
yt-dlp -I 1:5 -P downloads -o "%(playlist_index)03d - %(title).80B.%(ext)s" URL  # first 5 items
yt-dlp --download-archive downloads/archive.txt URL                          # skip already-downloaded
```

## Troubleshooting

- `Sign in to confirm you're not a bot` / 403: update yt-dlp; network may be restricted in this environment (check the proxy output). Cookies (`--cookies file.txt`) only if the user supplies them.
- `Requested format is not available`: run `-F` and choose from the list, or fall back with `/b`.
- `ffmpeg not found`: install it (`apt-get install -y ffmpeg`) or choose a pre-merged format with `-f b`.
- Verbose debugging: add `-v`.

After downloading, report the output file path(s), size, and duration to the user.
