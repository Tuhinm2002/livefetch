# livefetch

A neofetch-style system header plus a **live, responsive terminal dashboard**, written in pure bash.
No Python packages, no `psutil`, no `rich`: it reads `/proc` and `/sys` directly, so it runs on almost any Linux.

```
┌─ SYSTEM ─────────────────────────────────────────────────────────────┐
│     .--.      user@host                                              │
│    |o_o |     OS       Arch Linux x86_64                             │
│    |:_/ |     Kernel   6.x.x                                         │
│   //   \ \    Uptime   3h 12m                                        │
│  (|     | )   CPU      AMD Ryzen 7 (16)                              │
└──────────────────────────────────────────────────────────────────────┘
┌─ CPU ───────────────────────┐┌─ TOP PROCESSES ─────────────────────┐
│ Usage  ███░░░░░░░░░░░░  18% ││ PID    PROCESS               CPU%   │
│ Cores  ▂▁▃▁▁▅▁▂▁▁▁▃▁▁▁▂     ││ 4242   firefox               4.2    │
└─────────────────────────────┘└─────────────────────────────────────┘
```

## Features

- **Live stats** that refresh every second: CPU (total and per core), RAM, swap, disk, network speed with sparklines, temperature, load
- **Top processes** with true live CPU % (computed from `/proc/<pid>/stat`, not lifetime averages)
- **GPU** stats for NVIDIA (`nvidia-smi`) and AMD (sysfs)
- **Neofetch-style header** with a logo, distro, kernel, uptime, shell and package count
- **Responsive**: adapts to the terminal size and redraws instantly on resize
- **Custom logo**: use your own ASCII art or convert a PNG
- **Works from bash, zsh or fish**: the script runs under bash regardless of your login shell

## Requirements

| Requirement | Notes |
|---|---|
| Linux | Uses `/proc` and `/sys`. macOS and BSD are not supported. |
| bash 4.2 or newer | Check with `bash --version`. Present on virtually every Linux system. |
| A UTF-8 terminal | For box and bar characters. Any modern terminal works. |
| Python 3 + Pillow | **Optional**, only for converting a PNG to a logo. |

Not sure which shell you use? Run `echo $SHELL`.
The install commands below are the same for **bash, zsh and fish**.

---

## Install

### 1. Get the code

```sh
git clone https://github.com/YOUR_USERNAME/livefetch.git
cd livefetch
```

### 2. Run the installer

```sh
sh install.sh
```

This works the same in bash, zsh and fish. It:

1. copies the script to `~/.local/bin/livefetch`
2. creates `~/.config/livefetch/` for your custom logo
3. adds `~/.local/bin` to your `PATH` if it's missing (using `~/.bashrc`, `~/.zshrc`, or `fish_add_path` depending on your shell)

### 3. Open a new terminal and run it

```sh
livefetch
```

Press `q` to quit.

> If you see `command not found: livefetch`, either open a new terminal, or run the line for your shell from the section below.

---

## Manual install (without `install.sh`)

Pick the block for your shell.

### bash

```bash
mkdir -p ~/.local/bin ~/.config/livefetch
cp livefetch-dash.sh ~/.local/bin/livefetch
chmod +x ~/.local/bin/livefetch
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
livefetch
```

### zsh

```zsh
mkdir -p ~/.local/bin ~/.config/livefetch
cp livefetch-dash.sh ~/.local/bin/livefetch
chmod +x ~/.local/bin/livefetch
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc
livefetch
```

### fish

Fish has its own syntax: no `export`, no `~/.bashrc`, no `source ~/.zshrc`.

```fish
mkdir -p ~/.local/bin ~/.config/livefetch
cp livefetch-dash.sh ~/.local/bin/livefetch
chmod +x ~/.local/bin/livefetch
fish_add_path ~/.local/bin
livefetch
```

`fish_add_path` is saved permanently, so there is no config file to edit.

### Run without installing

```sh
bash livefetch-dash.sh          # refresh every 1s
bash livefetch-dash.sh 0.5      # refresh every 0.5s
```

---

## Usage

```sh
livefetch          # refresh every 1 second
livefetch 0.5      # faster
livefetch 2        # slower
```

| Key | Action |
|---|---|
| `q` or `Ctrl-C` | Quit |
| `h` | Cycle the header: auto, on, off |

### Layout and responsiveness

The dashboard picks the richest layout that fits your terminal and re-picks it when you resize.

| Terminal size | What you get |
|---|---|
| 100+ columns | Two columns |
| 60-99 columns | One stacked column |
| Under 60 columns | No logo box, one-line header |
| Under 40 columns | Process list drops the PID column |
| Under 36 columns or 8 rows | "Terminal too small" message |

For the full logo header, the two-column layout needs about **31 rows**, or about **25 rows** in compact mode. If the logo is hidden, the footer says so (for example `header: auto (no room for logo)`). Enlarge the window, reduce the font size with `Ctrl` and `-`, or press `h` to force the header on.

---

## Custom logo

`livefetch` reads **one fixed file**:

```
~/.config/livefetch/logo.txt
```

If it doesn't exist, the default penguin is used. The file is read at startup, so restart `livefetch` after changing it.

### Option A: your own ASCII art

Create the file with any editor:

```sh
mkdir -p ~/.config/livefetch
nano ~/.config/livefetch/logo.txt
```

Rules for the art:

- **Plain text only.** No color escape codes, because they break alignment.
- **No tabs** (convert with `expand -t4`).
- **No emoji or CJK characters.** Block characters such as `█ ▀ ▄` are fine.
- **No blank lines at the end.**
- **About 7-10 lines tall and under 30 columns wide.**

### Option B: convert a PNG or JPG

Install Pillow once:

| Distro | Command |
|---|---|
| Arch / Manjaro / EndeavourOS | `sudo pacman -S python-pillow` |
| Debian / Ubuntu / Mint | `sudo apt install python3-pil` |
| Fedora | `sudo dnf install python3-pillow` |
| openSUSE | `sudo zypper install python3-Pillow` |
| Alpine | `sudo apk add py3-pillow` |

Convert and install the logo in one step (works in bash, zsh and fish):

```sh
python3 png2logo.py mylogo.png 24 --install
```

Then run `livefetch`.

| Flag | Meaning |
|---|---|
| `24` | Width in characters. Try 16-28; keep the result at 7-10 lines. |
| `--invert` | Use this if the result looks like a negative. |
| `--install` | Save to `~/.config/livefetch/logo.txt`. Without it, the art is only printed. |

Tips: simple, high-contrast logos with a transparent background work best. Photos turn into noise at this size.

### Change the logo color

In `livefetch-dash.sh`, find this line in `header_panel` and change `${YEL}` to `${CYN}`, `${GRN}` or `${RED}`:

```bash
BODY+=("${YEL}${lg}${C0}  ${INFO[i]:-}")
```

If you installed with `install.sh`, re-run `sh install.sh` afterwards to copy the edited script.

### Reset to the default logo

```sh
rm ~/.config/livefetch/logo.txt
```

---

## Update

```sh
cd livefetch
git pull
sh install.sh
```

## Uninstall

```sh
sh install.sh --uninstall   # remove the command, keep your logo
sh install.sh --purge       # remove the command and ~/.config/livefetch
```

The PATH line added to your shell config is harmless and can stay.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| `command not found: livefetch` | Open a new terminal. Otherwise, bash/zsh: `export PATH="$HOME/.local/bin:$PATH"`. fish: `fish_add_path ~/.local/bin`. |
| `needs bash >= 4.2` | Your bash is too old. Update it, or you may be on macOS, which isn't supported. |
| Boxes or bars show as `?` or garbage | Run `export LANG=en_US.UTF-8` (fish: `set -x LANG en_US.UTF-8`) and check that your terminal font has box-drawing characters. |
| Logo is not showing | The terminal is too small. Look at the footer hint, enlarge the window, or press `h`. |
| Custom logo ignored | The file must be exactly `~/.config/livefetch/logo.txt`. Restart `livefetch` after changing it. |
| Logo is misaligned | Remove color codes, tabs and wide characters. Check with `cat -A ~/.config/livefetch/logo.txt`. |
| Temperature shows `n/a` | Normal on VMs, WSL and some laptops. Check `ls /sys/class/hwmon/*/name`. |
| GPU says "No live GPU stats" | Only NVIDIA (needs `nvidia-smi`) and AMD (sysfs) are supported. Intel GPUs show the name only. |
| Heredoc (`<<EOF`) fails in fish | Fish has no heredocs. Use a text editor, or run the command inside `bash -c '...'`. |
| Screen is messed up after a crash | Run `reset`. |

## How it works

- CPU and per-core usage: delta of `/proc/stat` between refreshes
- Memory: `/proc/meminfo`. Network: delta of `/proc/net/dev` (loopback, docker, veth and bridge interfaces excluded)
- Processes: delta of `/proc/<pid>/stat`
- Temperature: `/sys/class/hwmon` (`coretemp`, `k10temp`, `cpu_thermal`, ...) with a thermal-zone fallback
- GPU: `nvidia-smi` (polled every 2 s) or `/sys/class/drm/card*/device`

## Repository layout

```
livefetch/
├── livefetch-dash.sh   the dashboard (pure bash)
├── install.sh          installer / uninstaller (POSIX sh)
├── png2logo.py         PNG/JPG to ASCII logo converter (needs Pillow)
└── README.md
```

## License

Add a `LICENSE` file of your choice (MIT is common).
