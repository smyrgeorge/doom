# Voice input

Speak instead of typing: the text lands where the cursor was, your agent's prompt too. It's transcribed on this
machine by [whisper.cpp](https://github.com/ggml-org/whisper.cpp), through
[whisper.el](https://github.com/natrys/whisper.el): nothing is sent anywhere.

## Setting up

`scripts/whisper.sh` downloads whisper.cpp at a release, builds it (Metal on Apple Silicon), downloads its model and
checks that it transcribes a sample. All of it goes in this repository's `.whisper/`, kept out of git. Run it by hand:
`scripts/tools.sh` doesn't.

| Command | What |
|---|---|
| `scripts/whisper.sh` | Install, or update after its release changes in the script (nothing done when up to date) |
| `scripts/whisper.sh MODEL...` | Other models too: `small`, `base.en`... (whisper.cpp's `models/download-ggml-model.sh` lists them) |
| `scripts/whisper.sh --check` | Only check |

The model is `large-v3-turbo-q5_0` (about 550 MB): good at English and Greek alike. The script needs git, cmake, a C++
compiler and curl, and says how to install any that's missing. Recording needs ffmpeg.

On macOS, Emacs records from the system's input (System Settings > Sound > Input), and macOS asks for the microphone
the first time.
