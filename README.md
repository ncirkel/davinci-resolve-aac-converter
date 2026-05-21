# davinci-resolve-aac-converter

DaVinci Resolve's free Linux build can't mux AAC audio into MP4 (licensing). Its
native MP4 export ships a FLAC audio track instead, which most players, social
platforms, and upload pipelines refuse to handle.

This is a small systemd user service that watches a render directory and
automatically rewrites any new MP4 with a FLAC audio track into the same
container with **AAC audio**, **leaving the video stream untouched** (ffmpeg
`-c:v copy` — no re-encoding, no quality loss, takes seconds). The original
FLAC file is moved to an `_flac_originals/` archive subfolder.

## What you get

- `render-aac-convert.sh` — per-file worker. Checks the audio codec with
  `ffprobe`; only acts on files whose first audio stream is FLAC. Skips its own
  output and anything else. Atomically swaps the file when done.
- `render-aac-watch.sh` — thin `inotifywait` loop over the render directory.
- `render-aac.service` — systemd `--user` unit. Auto-starts on login, restarts
  on failure, runs at `Nice=10` so it doesn't compete with Resolve.

## Requirements

- Linux with systemd (tested on Kubuntu).
- `ffmpeg` and `inotify-tools` from the distro:

  ```
  sudo apt install ffmpeg inotify-tools
  ```

## Install

1. Clone:

   ```
   git clone https://github.com/ncirkel/davinci-resolve-aac-converter.git
   cd davinci-resolve-aac-converter
   ```

2. **Edit the render directory path** in `render-aac-watch.sh`:

   ```
   RENDER_DIR="/run/media/nander/Data 1/Render"
   ```

   Change this to wherever Resolve drops your renders.

3. Copy the scripts and the unit into place:

   ```
   install -m 755 render-aac-convert.sh render-aac-watch.sh ~/.local/bin/
   install -m 644 -D render-aac.service ~/.config/systemd/user/render-aac.service
   ```

4. Enable and start:

   ```
   systemctl --user daemon-reload
   systemctl --user enable --now render-aac.service
   ```

5. (Optional) keep the service running when no graphical session is logged in:

   ```
   sudo loginctl enable-linger "$USER"
   ```

## Verify

```
systemctl --user status render-aac.service
journalctl --user -u render-aac -f
```

Drop a fresh Resolve render into the watched directory. Within a second of the
render finishing you should see:

```
convert: MyRender.mp4 (flac -> aac 320k, video stream copy)
done: MyRender.mp4 (original archived to _flac_originals/)
```

The converted file keeps the original filename. The FLAC original lives at
`<RENDER_DIR>/_flac_originals/MyRender.mp4` — delete that folder whenever
you're confident in the AAC versions.

## Encoder & bitrate

ffmpeg's built-in `aac` encoder at 320 kbit/s stereo. Quality is transparent
for most material and no extra repos are needed. To change, edit the ffmpeg
invocation in `render-aac-convert.sh`:

```
-c:a aac -b:a 320k
```

If you regularly render 5.1 surround, also change `-map 0:a?` to map all audio
streams the way you need and consider bumping the bitrate.

## Safety notes

- The worker only acts on files whose **first audio stream is FLAC**. Anything
  else (AAC, no audio, unreadable) is skipped. This is why dropping your
  existing already-AAC archive into the watched directory is harmless.
- The original is moved out of the way **before** the new file is written into
  place. A failure during the second move restores the original.
- The watcher is non-recursive — files inside `_flac_originals/` are ignored.
- The MP4 muxer auto-generates a clean timecode (`tmcd`) reference stream from
  the video's `timecode` tag, so your Resolve timecode is preserved in the
  output.

## Uninstall

```
systemctl --user disable --now render-aac.service
rm ~/.config/systemd/user/render-aac.service
rm ~/.local/bin/render-aac-convert.sh ~/.local/bin/render-aac-watch.sh
systemctl --user daemon-reload
```

## License

MIT.
