# Voice input

Speak instead of typing: the text lands where the cursor was, your agent's prompt too. It's transcribed on this
machine by [whisper.cpp](https://github.com/ggml-org/whisper.cpp), through
[whisper.el](https://github.com/natrys/whisper.el): nothing is sent anywhere.

| Key | Action |
|---|---|
| `SPC i v` (`M-SPC i v` while typing) | Record; again, stop and transcribe |
| `SPC u SPC i v` | The same, and in your agent's prompt, send it |
| `Esc` / `C-g` (while recording) | Cancel: nothing transcribed |
| `M-x whisper-file` | Transcribe an audio or video file, at the cursor |

The text lands where the cursor was when you started, even if you moved meanwhile, with the cursor after it:

- **Your agent**: at the end of its prompt, not sent, so you read it before `RET`. While the agent works, it goes in
  once the prompt is back.
- **A terminal**: typed into it.
- **A read-only buffer** (Magit, a transcript): copied instead.

A notice over the window says it's recording (its time, Stop, Cancel), then transcribing. If nothing was heard, it says
where to allow Emacs the microphone (System Settings > Privacy & Security > Microphone, "Open settings").

Your [voice notes to a crew](telegram.md#a-crew-in-a-group) on Telegram are transcribed here the same way.

## Setting up

`scripts/whisper.sh` downloads whisper.cpp at a release, builds it (Metal on Apple Silicon), downloads its model and
checks that it transcribes a sample. All of it goes in this repository's `.whisper/`, kept out of git. Run it by hand:
`scripts/tools.sh` doesn't.

| Command | What |
|---|---|
| `scripts/whisper.sh` | Install, or update after its release changes in the script (nothing done when up to date) |
| `scripts/whisper.sh MODEL...` | Other models too: `small`, `base.en`... (whisper.cpp's `models/download-ggml-model.sh` lists them) |
| `scripts/whisper.sh --check` | Only check |
| `scripts/whisper.sh --upgrade` | whisper.cpp's latest release, if newer: built, tested, and committed when the tests pass; otherwise the release before is built again |

The model is `large-v3-turbo-q5_0` (about 550 MB): good at English and Greek alike. The script needs git, cmake, a C++
compiler and curl, and says how to install any that's missing. Recording needs ffmpeg.

On macOS, Emacs records from the system's input (System Settings > Sound > Input), and macOS asks for the microphone
the first time.

## Language and words

The spoken language is detected. A short clip can be taken for another language: `M-x whisper-select-language` sets
one. whisper is told the project's name, and the words you list, so it spells them as written. In `config.el`:

```emacs-lisp
(setq +my/voice-language "el"                     ; always Greek
      +my/voice-words '("sqlx4k" "agent-shell")   ; spelled as written
      +my/voice-model "small")                    ; after scripts/whisper.sh small
```
