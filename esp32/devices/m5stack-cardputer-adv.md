# M5Stack Cardputer ADV: fixes and a reply layout for the 135 px screen

The upstream Cardputer ADV port (experimental) builds and boots, but on the
units tested here it could not hold a Muse session, and replies in Chinese
didn't show. This fork's changes make it usable day to day. Everything is
gated on `CONFIG_MUSE_BOARD_M5STACK_CARDPUTER_ADV`, so other boards build
exactly as upstream.

Tested on a Cardputer ADV (ESP32-S3FN8, 8 MB flash, no PSRAM) with ESP-IDF
v6.0.3, built natively on Windows.

## What changed

### 1. The session fits in internal RAM (`main/noise_control.cpp`)

**Symptom:** the screen shows "Can't reach Muse"; the log repeats
`link.noise_ctrl: session buffer alloc failed` right after
`WebSocket upgraded to /v1/noise`. TLS to the VM works.

**Cause:** with no PSRAM, the session needs three 17 KB internal blocks
(WebSocket receive, decrypted frame, reassembly) next to Wi-Fi, TLS and the
display. Shrinking them to 12 KB (as the AtomS3 and AI Passport do) isn't an
option: Muse sends chat replies in frames of about 16 KB, and a 12 KB buffer
ends with "Reply too long".

**Fix:**

- `INBOUND_IN_PLACE`: each inbound frame is decrypted in place in `rx_buf`
  instead of into a separate `tf_scratch`. The WebSocket payload starts at
  `rx_buf[0]` and is dispatched before the next read; mbedtls decrypts
  AES-GCM in place (TLS records are decrypted the same way). This saves a
  17 KB block and keeps full-size frames.
- `keep_session_buffers()`: the session's buffers (about 44 KB) are taken once,
  from `noise_ctrl_init()` early in boot while internal RAM is still whole,
  and reused by every session and reconnect (wiped, not freed, when a session
  ends). Allocating them per session failed whenever the heap had fragmented:
  in one run, 84 KB free but no block over 31 KB, and 97 failed attempts in
  five minutes. Upstream holds the session task's stack from boot for the
  same reason on PSRAM boards (`reserve_stack()`).

Result: the session comes up on the first try (three boots out of three),
long replies arrive whole, and internal RAM settles at about 40 KB free with
a 15 to 19 KB largest block; the lowest seen during a TLS handshake is 15 KB.

### 2. Chinese, Japanese and Korean replies (`devices/sdkconfig.muse-m5stack-cardputer-adv`)

`CONFIG_MUSE_CJK_FONT=y`: Unifont's CJK, about 1.2 MB of flash and no RAM. The
app is 3.35 MB against a 3.875 MB `ota_0`. Unifont rather than Noto, as Muse
often answers in traditional characters, which Noto's GB2312 set lacks.

### 3. Replies beside Muse (`components/muse/muse_ui.c`)

`CONFIG_MUSE_SMALL_FULL_REPLY=y` gives replies the screen below the status
line, but upstream hides Muse while it answers. With `FULL_REPLY_MUSE_PX`
(64 on this board, 0 elsewhere), Muse shrinks to 64 px (one pixel a cell,
via the existing `set_canvas_px()`) in a column on the left, and the reply,
left-aligned, fills the other 176 px: about 10 CJK characters a line, five
lines a page. Muse returns to 90 px in the middle when the reply ends.

### 4. Text sizes and mixed CJK and Latin (`components/muse/muse_ui.c`)

- The Text size steps are one smaller on this board: unscii-8, Montserrat 12
  (the default), 14, 16 and 20.
- `full_mixed_font()`: a page with CJK in it shows its Latin in the Text size
  font, not unscii-16's large pixel letters, with CJK from the caption font's
  fallbacks. Its line is tall enough for both (18 px), so the tops of the first
  line's characters are no longer cut.
- The pager measures pages with the same font (`full_glyph_px()`). Measured
  with Montserrat alone, CJK had no width, and the label wrapped the pager's
  lines a second time.
- CJK pages here allow 42 columns. The pager counts a Latin letter as a
  column like a CJK character, and upstream's 10 columns (the 16 px cell) cut
  any line with an English word in it short. Lines are bounded by pixels.

## Build and flash

The board is in the upstream list: `tools/muse/board.sh build cardputer-adv`
on macOS or Linux. On Windows, with ESP-IDF v6.0.3 installed natively,
`tools/muse/build-cardputer-adv.ps1` runs the same build, then:

```sh
cd build-muse-m5stack-cardputer-adv
python -m esptool --chip esp32s3 -p PORT -b 460800 write-flash "@flash_args"
```

Changing an option in the sdkconfig overlay needs the build's generated
`sdkconfig` deleted first. The SDK token can stay out of the build: after
flashing, send `>sdk_token=mgst_...` on the serial console (115200), and the
device answers `@sdk_token ok`, stores it and restarts. Back up the original
firmware first, as the [devices README](README.md#cardputer-adv-port) shows.

On the device: hold GO or Space to talk; Esc opens the menu; `;` `.` move up
and down and `,` `/` change values (Text size is there); Enter confirms
pairing in the Muse app (Settings > Devices > Developer mode > Add Device).

## Still not supported

Spoken replies, wake word, live voice, the home-network tunnel and images all
need PSRAM. Reconnecting after a network drop uses the same reserved buffers
but hasn't been tested by pulling the network.

---

## 中文摘要

上游的 Cardputer ADV 移植能编译、能开机，但在我们测试的设备上会话起不来，中文回复也显示不出来。这个 fork 的改动都只对 Cardputer ADV 生效，其他板子的编译结果和上游完全一样。

1. **会话内存**：入站帧在 `rx_buf` 里原地解密，省掉一块 17 KB；会话缓冲区在开机时一次性申请好并一直复用，避免内存碎片化后重连失败。修好了 “Can't reach Muse”。
2. **中文显示**：开启 Unifont 中文字体（支持简繁），只占 flash，不占 RAM。
3. **回复布局**：回复时 Muse 缩到 64 px 放在左边，文字左对齐放在右边，每页约 5 行。
4. **字体和换行**：英文字号整体调小一档（默认 Montserrat 12）；中英混排时英文用 Text size 选的字体；分行测量和显示改用同一个字体，每行字数上限放宽到 42；行高改为 18 px，第一行不再被切。

Windows 上用 `tools/muse/build-cardputer-adv.ps1` 编译（需要 ESP-IDF v6.0.3），刷完后在串口发送 `>sdk_token=...` 写入 token。
