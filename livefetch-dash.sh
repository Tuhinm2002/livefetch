#!/usr/bin/env bash
# livefetch-dash - neofetch-style header + live system dashboard, pure bash
# Usage: ./livefetch-dash.sh [refresh_seconds]
# Keys:  q = quit   h = cycle header (auto / on / off)
# Responsive: adapts layout, header and detail level to the terminal size, live on resize
# Custom logo: ~/.config/livefetch/logo.txt

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 402 )); then
  echo "livefetch-dash needs bash >= 4.2" >&2; exit 1
fi

INTERVAL="${1:-1}"
[[ $INTERVAL =~ ^([0-9]+\.?[0-9]*|\.[0-9]+)$ ]] || INTERVAL=1
[[ $(locale charmap 2>/dev/null) == UTF-8 ]] || export LC_ALL=C.UTF-8
shopt -s extglob

# ---------- colours ----------
C0=$'\e[0m'; B=$'\e[1m'; DIM=$'\e[2m'
RED=$'\e[31m'; GRN=$'\e[32m'; YEL=$'\e[33m'; CYN=$'\e[36m'
BLK=(▁ ▂ ▃ ▄ ▅ ▆ ▇ █)

# ---------- terminal setup / cleanup ----------
trap 'tput cnorm; tput rmcup' EXIT
trap 'exit 0' INT TERM
RESIZED=0
trap 'RESIZED=1; printf "\e[2J"' WINCH
tput smcup; tput civis; printf '\e[2J'

# ---------- static info ----------
USER_NAME="${USER:-$(id -un)}"
HOST="$(hostname 2>/dev/null || cat /proc/sys/kernel/hostname)"
OS="$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-$(uname -s)}")"
KERNEL="$(uname -r)"; ARCH="$(uname -m)"; SYS="$(uname -s)"
SHELL_NAME="$(basename "${SHELL:-sh}")"
CORES="$(nproc 2>/dev/null || grep -c ^processor /proc/cpuinfo)"
CPU_MODEL="$(grep -m1 -E 'model name|Hardware|Model' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^ *//')"
[ -z "$CPU_MODEL" ] && CPU_MODEL="$(lscpu 2>/dev/null | awk -F: '/Model name/{gsub(/^ +/,"",$2);print $2;exit}')"
[ -z "$CPU_MODEL" ] && CPU_MODEL="$ARCH"
GPU_NAME="$(lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -1 | sed 's/.*: //')"
CLK_TCK="$(getconf CLK_TCK 2>/dev/null || echo 100)"
PAGE_KB=$(( $(getconf PAGESIZE 2>/dev/null || echo 4096) / 1024 ))

if   command -v dpkg-query >/dev/null; then PKGS="$(dpkg-query -f '.\n' -W 2>/dev/null | wc -l) (dpkg)"
elif command -v rpm        >/dev/null; then PKGS="$(rpm -qa 2>/dev/null | wc -l) (rpm)"
elif command -v pacman     >/dev/null; then PKGS="$(pacman -Qq 2>/dev/null | wc -l) (pacman)"
elif command -v apk        >/dev/null; then PKGS="$(apk info 2>/dev/null | wc -l) (apk)"
elif command -v xbps-query >/dev/null; then PKGS="$(xbps-query -l 2>/dev/null | wc -l) (xbps)"
else PKGS="n/a"; fi

SEP="$(printf -- '-%.0s' $(seq 1 $(( ${#USER_NAME} + ${#HOST} + 1 ))))"

LOGO=(
'    .--.    '
'   |o_o |   '
'   |:_/ |   '
'  //   \ \  '
' (|     | ) '
"/'\_   _/\`\\"
'\___)=(___/ '
)
CUSTOM="$HOME/.config/livefetch/logo.txt"
[ -r "$CUSTOM" ] && mapfile -t LOGO < "$CUSTOM"
LOGO_W=0
for l in "${LOGO[@]}"; do (( ${#l} > LOGO_W )) && LOGO_W=${#l}; done
HDR_H=$(( ${#LOGO[@]} > 9 ? ${#LOGO[@]} + 2 : 11 ))   # header box height (info has 9 lines)

# ---------- sensor discovery ----------
TEMP_FILE=""
for d in /sys/class/hwmon/hwmon*; do
  [[ -r $d/name ]] || continue
  read -r nm < "$d/name"
  case $nm in
    coretemp|k10temp|zenpower|cpu_thermal|cpu-thermal|soc_thermal|bcm2835_thermal)
      for t in "$d"/temp1_input "$d"/temp*_input; do
        [[ -r $t ]] && { TEMP_FILE=$t; break 2; }
      done ;;
  esac
done
if [[ -z $TEMP_FILE ]]; then
  for z in /sys/class/thermal/thermal_zone*; do
    [[ -r $z/temp ]] || continue
    read -r ty < "$z/type" 2>/dev/null
    case $ty in x86_pkg_temp|*cpu*|*soc*) TEMP_FILE=$z/temp; break ;; esac
    [[ -z $TEMP_FILE ]] && TEMP_FILE=$z/temp
  done
fi

GPU_MODE=none; AMD_DEV=""
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  GPU_MODE=nvidia
  if command -v timeout >/dev/null; then NVCMD=(timeout 2 nvidia-smi); else NVCMD=(nvidia-smi); fi
else
  for d in /sys/class/drm/card[0-9]/device; do
    [[ -r $d/gpu_busy_percent ]] && { GPU_MODE=amd; AMD_DEV=$d; break; }
  done
fi

# ---------- helpers ----------
vlen() { local s=${1//$'\e'\[*([0-9;])m/}; VL=${#s}; }          # visible length -> $VL

hr() {                                                            # bytes -> $HR
  local b=$1 i=0 d=0 u=(B KiB MiB GiB TiB)
  while (( b >= 1024 && i < 4 )); do d=$(( (b % 1024) * 10 / 1024 )); b=$(( b / 1024 )); i=$((i+1)); done
  if (( i == 0 )); then HR="$b B"; else HR="$b.$d ${u[i]}"; fi
}

fmt1() { F1="$(( $1 / 10 )).$(( $1 % 10 ))"; }                    # tenths -> $F1

bar() {                                                           # percent width -> $BAR
  local p=$1 w=$2 f col on off
  (( p < 0 )) && p=0; (( p > 100 )) && p=100
  f=$(( p * w / 100 )); col=$GRN
  (( p >= 60 )) && col=$YEL; (( p >= 85 )) && col=$RED
  printf -v on  '%*s' "$f" ''; on=${on// /█}
  printf -v off '%*s' "$(( w - f ))" ''; off=${off// /░}
  printf -v BAR '%s%s%s%s%s %3d%%' "$col" "$on" "$DIM" "$off" "$C0" "$p"
}

spark() {                                                         # values... -> $SPK
  local max=1 v; SPK=""
  for v in "$@"; do (( v > max )) && max=$v; done
  for v in "$@"; do SPK+=${BLK[v * 7 / max]}; done
}

add() { local p; printf -v p '%-8s' "$1"; BODY+=("${B}${CYN}${p}${C0} $2"); }

now_us() {
  if [[ -n $EPOCHREALTIME ]]; then NOW=${EPOCHREALTIME/[.,]/}
  else NOW=$(( $(date +%s%N) / 1000 )); fi
}

box() {                                                           # title width [height] ; BODY -> BOX
  local t=" $1 " w=$2 h=${3:-0} cw=$(( $2 - 4 )) n line pad top bot
  BOX=()
  n=$(( w - 3 - ${#t} )); (( n < 0 )) && n=0
  printf -v top '%*s' "$n" ''; top=${top// /─}
  BOX+=("${GRN}┌─${B}${t}${C0}${GRN}${top}┐${C0}")
  while (( h > 0 && ${#BODY[@]} < h - 2 )); do BODY+=(""); done
  for line in "${BODY[@]}"; do
    vlen "$line"; n=$(( cw - VL )); (( n < 0 )) && n=0
    printf -v pad '%*s' "$n" ''
    BOX+=("${GRN}│${C0} ${line}${C0}${pad} ${GRN}│${C0}")
  done
  printf -v bot '%*s' "$(( w - 2 ))" ''; bot=${bot// /─}
  BOX+=("${GRN}└${bot}┘${C0}")
}

# ---------- samplers ----------
declare -A PT_TOTAL PT_IDLE PT NPT
CORE_PCT=(); CPU_PCT=0
sample_cpu() {
  local name u n s i w irq sirq st rest idle total dt di p
  CORE_PCT=()
  while read -r name u n s i w irq sirq st rest; do
    [[ $name == cpu* ]] || break
    idle=$(( i + w )); total=$(( u + n + s + i + w + irq + sirq + st ))
    dt=$(( total - ${PT_TOTAL[$name]:-0} )); di=$(( idle - ${PT_IDLE[$name]:-0} ))
    p=0; (( dt > 0 )) && p=$(( 100 * (dt - di) / dt ))
    if [[ $name == cpu ]]; then CPU_PCT=$p; else CORE_PCT+=("$p"); fi
    PT_TOTAL[$name]=$total; PT_IDLE[$name]=$idle
  done < /proc/stat
}

sample_mem() {
  local k v r
  while read -r k v r; do
    case $k in
      MemTotal:) MT=$v;; MemAvailable:) MA=$v;;
      SwapTotal:) ST=$v;; SwapFree:) SF=$v;;
    esac
  done < /proc/meminfo
  : "${MA:=0}"
}

sample_freq() {
  local f s=0 n=0 v k
  FREQ=""
  for f in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
    [[ -r $f ]] || continue
    read -r v < "$f" 2>/dev/null && { s=$(( s + v )); n=$(( n + 1 )); }
  done
  if (( n > 0 )); then FREQ="$(( s / n / 1000 )) MHz"; return; fi
  while IFS=: read -r k v; do
    if [[ $k == "cpu MHz"* ]]; then v=${v%.*}; FREQ="${v# } MHz"; break; fi
  done < /proc/cpuinfo
}

sample_temp() {
  TEMP=""
  [[ -n $TEMP_FILE ]] && read -r tv < "$TEMP_FILE" 2>/dev/null && TEMP=$(( tv / 1000 ))
}

DISK_T=-100
sample_disk() {
  (( SECONDS - DISK_T < 5 )) && return
  DISK_T=$SECONDS
  local D dt du dp
  mapfile -t D < <(df -P / 2>/dev/null)
  read -r _ dt du _ dp _ <<< "${D[1]}"
  DISK_TOT=$(( ${dt:-0} * 1024 )); DISK_USED=$(( ${du:-0} * 1024 )); DISK_PCT=${dp%\%}
  : "${DISK_PCT:=0}"
}

PRX=""; RRX=0; RTX=0; RX0=0; TX0=0; RXH=(); TXH=()
for ((i=0; i<60; i++)); do RXH+=(0); TXH+=(0); done
sample_net() {
  local el=$1 rx tx
  read -r rx tx < <(awk '
    NR>2 { sub(/^ +/,""); split($0,a,/[: ]+/);
           if (a[1] !~ /^(lo|docker|veth|br-|virbr)/) { r+=a[2]; t+=a[10] } }
    END  { printf "%.0f %.0f\n", r, t }' /proc/net/dev)
  if [[ -n $PRX ]] && (( el > 0 )); then
    RRX=$(( (rx - PRX) * 1000000 / el )); RTX=$(( (tx - PTX) * 1000000 / el ))
    (( RRX < 0 )) && RRX=0; (( RTX < 0 )) && RTX=0
  else
    RRX=0; RTX=0; RX0=$rx; TX0=$tx
  fi
  PRX=$rx; PTX=$tx
  RXH+=("$RRX"); TXH+=("$RTX")
  RXH=("${RXH[@]: -60}"); TXH=("${TXH[@]: -60}")
}

TOP=()
sample_procs() {
  local el=$1 f line rest pid comm ticks rss d c10 m10 prev
  local -a F PROCS=()
  NPT=()
  for f in /proc/[0-9]*/stat; do
    { line=$(<"$f"); } 2>/dev/null || continue
    [[ -n $line ]] || continue
    pid=${line%% *}
    comm=${line#*\(}; comm=${comm%\)*}
    rest=${line##*) }
    read -ra F <<< "$rest"
    ticks=$(( F[11] + F[12] )); rss=${F[21]:-0}
    c10=0
    prev=${PT[$pid]}
    if [[ -n $prev && $el -gt 0 ]]; then
      d=$(( ticks - prev )); (( d < 0 )) && d=0
      c10=$(( d * 1000000000 / (CLK_TCK * el) ))
    fi
    NPT[$pid]=$ticks
    m10=0; (( MT > 0 )) && m10=$(( rss * PAGE_KB * 1000 / MT ))
    PROCS+=("$c10 $pid $m10 $comm")
  done
  PT=(); for pid in "${!NPT[@]}"; do PT[$pid]=${NPT[$pid]}; done
  mapfile -t TOP < <(printf '%s\n' "${PROCS[@]}" | sort -k1,1nr -k3,3nr | head -n 15)
}

GPU_REC=(); GPU_T=-100
sample_gpu() {
  (( SECONDS - GPU_T < 2 )) && return
  GPU_T=$SECONDS; GPU_REC=()
  local out n u mu mt t v
  case $GPU_MODE in
    nvidia)
      out=$("${NVCMD[@]}" --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu \
            --format=csv,noheader,nounits 2>/dev/null) || return
      while IFS=, read -r n u mu mt t; do
        u=${u// /}; mu=${mu// /}; mt=${mt// /}; t=${t// /}
        for v in u mu mt t; do [[ ${!v} =~ ^[0-9]+$ ]] || printf -v "$v" 0; done
        GPU_REC+=("$n|$u|$mu|$mt|$t")
      done <<< "$out" ;;
    amd)
      read -r u < "$AMD_DEV/gpu_busy_percent" 2>/dev/null || u=0
      mu=0; mt=0
      [[ -r $AMD_DEV/mem_info_vram_used  ]] && { read -r v < "$AMD_DEV/mem_info_vram_used";  mu=$(( v / 1048576 )); }
      [[ -r $AMD_DEV/mem_info_vram_total ]] && { read -r v < "$AMD_DEV/mem_info_vram_total"; mt=$(( v / 1048576 )); }
      t=0
      for v in "$AMD_DEV"/hwmon/hwmon*/temp1_input; do
        [[ -r $v ]] && { read -r t < "$v"; t=$(( t / 1000 )); break; }
      done
      GPU_REC+=("${GPU_NAME:-AMD GPU}|$u|$mu|$mt|$t") ;;
  esac
}

# ---------- panels (each appends boxed lines to COL) ----------
# COMPACT=1 (set by build_frame) makes every panel use fewer rows.
calc_uptime() {
  local up d h mn
  read -r up _ < /proc/uptime; up=${up%.*}
  d=$(( up / 86400 )); h=$(( up % 86400 / 3600 )); mn=$(( up % 3600 / 60 ))
  UPS=""; (( d > 0 )) && UPS="${d}d "; UPS+="${h}h ${mn}m"
}

bar_width() { BW=$(( $1 - 14 )); (( BW < 6 )) && BW=6; (( BW > 60 )) && BW=60; }

header_panel() {
  local PW=$1 cw=$(( $1 - 4 )) IW i n m lg
  IW=$(( cw - LOGO_W - 2 )); (( IW < 20 )) && IW=20
  INFO=(); BODY=(); calc_uptime
  irow() { local p; printf -v p '%-8s' "$1"; INFO+=("${B}${CYN}${p}${C0} ${2:0:$(( IW - 9 ))}"); }
  INFO+=("${B}${CYN}${USER_NAME}${C0}@${B}${CYN}${HOST}${C0}")
  INFO+=("$SEP")
  irow OS       "$OS $ARCH"
  irow Kernel   "$KERNEL"
  irow Uptime   "$UPS"
  irow Shell    "$SHELL_NAME"
  irow Packages "$PKGS"
  irow CPU      "$CPU_MODEL ($CORES)"
  irow GPU      "${GPU_NAME:-n/a}"
  n=${#INFO[@]}; m=${#LOGO[@]}; (( m > n )) && n=$m
  for ((i=0; i<n; i++)); do
    printf -v lg '%-*s' "$LOGO_W" "${LOGO[i]:-}"
    BODY+=("${YEL}${lg}${C0}  ${INFO[i]:-}")
  done
  box "SYSTEM" "$PW"; COL+=("${BOX[@]}")
}

slim_header() {                                                   # one line, no logo -> $SLIM
  local s; calc_uptime
  s="${USER_NAME}@${HOST} │ ${OS} │ ${KERNEL} │ up ${UPS}"
  SLIM="${B}${CYN}${s:0:$1}${C0}"
}

cpu_panel() {
  local PW=$1 cw=$(( $1 - 4 )) p s col tt l1 l2 l3
  bar_width "$cw"; BODY=()
  bar "$CPU_PCT" "$BW"; add "Usage" "$BAR"
  s=""; for p in "${CORE_PCT[@]}"; do s+=${BLK[p * 7 / 100]}; done
  if [[ -n $TEMP ]]; then
    col=$GRN; (( TEMP >= 65 )) && col=$YEL; (( TEMP >= 80 )) && col=$RED
    tt="${col}${TEMP}°C${C0}"
  else tt="n/a"; fi
  read -r l1 l2 l3 _ < /proc/loadavg
  add "Cores" "${GRN}${s:0:$(( cw - 9 ))}${C0}"
  if (( COMPACT )); then
    add "Freq" "${FREQ:-n/a} · ${tt} · load ${l1}"
  else
    add "Freq" "${FREQ:-n/a} · ${CORES} cores"
    add "Temp" "$tt"
    add "Load" "$l1 $l2 $l3"
  fi
  box "CPU" "$PW"; COL+=("${BOX[@]}")
}

mem_panel() {
  local PW=$1 cw=$(( $1 - 4 )) used tot avail dused dtot txt
  bar_width "$cw"; BODY=()
  bar $(( (MT - MA) * 100 / MT )) "$BW"; add "RAM" "$BAR"
  hr $(( (MT - MA) * 1024 )); used=$HR; hr $(( MT * 1024 )); tot=$HR; hr $(( MA * 1024 )); avail=$HR
  hr "$DISK_USED"; dused=$HR; hr "$DISK_TOT"; dtot=$HR
  if (( COMPACT )); then
    bar "$DISK_PCT" "$BW"; add "Disk /" "$BAR"
    txt="${used}/${tot} · ${dused}/${dtot}"; add "" "${txt:0:$(( cw - 9 ))}"
  else
    add "" "$used / $tot (free $avail)"
    if (( ST > 0 )); then
      bar $(( (ST - SF) * 100 / ST )) "$BW"; add "Swap" "$BAR"
    else add "Swap" "none"; fi
    bar "$DISK_PCT" "$BW"; add "Disk /" "$BAR"
    add "" "$dused / $dtot"
  fi
  box "MEMORY & DISK" "$PW"; COL+=("${BOX[@]}")
}

net_panel() {
  local PW=$1 cw=$(( $1 - 4 )) sw r r2 a b
  BODY=()
  if (( COMPACT )); then
    hr "$RRX"; r=$HR; hr "$RTX"; r2=$HR
    add "Net" "${GRN}↓${C0} ${r}/s  ${YEL}↑${C0} ${r2}/s"
  else
    sw=$(( cw - 24 )); (( sw < 0 )) && sw=0; (( sw > 30 )) && sw=30
    hr "$RRX"; printf -v r '%-12s' "${HR}/s"
    SPK=""; (( sw > 0 )) && spark "${RXH[@]: -$sw}"
    add "Down" "${GRN}↓${C0} $r ${GRN}${SPK}${C0}"
    hr "$RTX"; printf -v r '%-12s' "${HR}/s"
    SPK=""; (( sw > 0 )) && spark "${TXH[@]: -$sw}"
    add "Up" "${YEL}↑${C0} $r ${YEL}${SPK}${C0}"
    hr $(( PRX - RX0 )); a=$HR; hr $(( PTX - TX0 )); b=$HR
    add "Session" "↓ $a  ↑ $b"
  fi
  box "NETWORK" "$PW"; COL+=("${BOX[@]}")
}

gpu_panel() {
  local PW=$1 cw=$(( $1 - 4 )) rec n u mu mt t col tail nw
  bar_width "$cw"; BODY=()
  if (( ${#GPU_REC[@]} == 0 )); then
    (( COMPACT )) && return                                       # nothing to show: skip panel
    BODY+=("${YEL}No live GPU stats available${C0}")
    [[ -n $GPU_NAME ]] && BODY+=("${GPU_NAME:0:$cw}")
  else
    for rec in "${GPU_REC[@]:0:2}"; do
      IFS='|' read -r n u mu mt t <<< "$rec"
      if (( COMPACT )); then
        tail=" ${u}%"; (( mt > 0 )) && tail+=" ${mu}/${mt}M"; tail+=" ${t}°C"
        nw=$(( cw - ${#tail} )); (( nw < 0 )) && nw=0
        BODY+=("${B}${n:0:$nw}${C0}${tail}")
      else
        BODY+=("${B}${n:0:$cw}${C0}")
        bar "$u" "$BW"; add "Usage" "$BAR"
        if (( mt > 0 )); then
          bar $(( mu * 100 / mt )) "$BW"; add "VRAM" "$BAR"
          add "" "$mu / $mt MiB"
        fi
        col=$GRN; (( t >= 70 )) && col=$YEL; (( t >= 85 )) && col=$RED
        add "Temp" "${col}${t}°C${C0}"
      fi
    done
  fi
  box "GPU" "$PW"; COL+=("${BOX[@]}")
}

proc_panel() {
  local PW=$1 PH=$2 cw=$(( $1 - 4 )) n nw i line cpu pid mem name c m col fmt
  n=$(( PH - 3 )); (( n < 1 )) && n=1; (( n > 15 )) && n=15
  BODY=()
  if (( cw >= 40 )); then
    nw=$(( cw - 22 )); fmt='%-7s %-*s %6s %6s'
    printf -v line "$fmt" PID "$nw" PROCESS "CPU%" "MEM%"
  else                                                            # narrow: drop the PID column
    nw=$(( cw - 14 )); (( nw < 4 )) && nw=4; fmt='%s %-*s %6s %6s'
    printf -v line '%-*s %6s %6s' "$nw" PROCESS "CPU%" "MEM%"
  fi
  BODY+=("${B}${CYN}${line}${C0}")
  for ((i=0; i<n && i<${#TOP[@]}; i++)); do
    read -r cpu pid mem name <<< "${TOP[i]}"
    fmt1 "$cpu"; c=$F1; fmt1 "$mem"; m=$F1
    if (( cw >= 40 )); then
      printf -v line '%-7s %-*s %6s %6s' "$pid" "$nw" "${name:0:$nw}" "$c" "$m"
    else
      printf -v line '%-*s %6s %6s' "$nw" "${name:0:$nw}" "$c" "$m"
    fi
    col=""; (( cpu >= 500 )) && col=$YEL; (( cpu >= 800 )) && col=$RED
    BODY+=("${col}${line}${C0}")
  done
  box "TOP PROCESSES" "$PW" "$PH"; COL+=("${BOX[@]}")
}

# ---------- responsive frame ----------
# build_frame <header level 2=logo box,1=one line,0=none> <compact 0|1>
# Uses ROWS, COLS, two from render() via dynamic scope.
build_frame() {
  local hl=$1 COMPACT=$2 LW RW i max bl br used ph gh
  local -a HL=()
  FR=()
  case $hl in
    2) COL=(); header_panel "$COLS"; HL=("${COL[@]}") ;;
    1) slim_header "$COLS"; HL=("$SLIM") ;;
  esac

  if (( two )); then
    LW=$(( COLS / 2 )); RW=$(( COLS - LW ))
    COL=(); cpu_panel "$LW"; mem_panel "$LW"; net_panel "$LW"; LEFT=("${COL[@]}")
    COL=(); gpu_panel "$RW"; gh=${#COL[@]}
    proc_panel "$RW" $(( ${#LEFT[@]} - gh )); RIGHT=("${COL[@]}")
    max=${#LEFT[@]}; (( ${#RIGHT[@]} > max )) && max=${#RIGHT[@]}
    printf -v bl '%*s' "$LW" ''; printf -v br '%*s' "$RW" ''
    FR=("${HL[@]}")
    for ((i=0; i<max; i++)); do FR+=("${LEFT[i]:-$bl}${RIGHT[i]:-$br}"); done
  else
    COL=(); cpu_panel "$COLS"; mem_panel "$COLS"; net_panel "$COLS"; gpu_panel "$COLS"
    used=$(( ${#HL[@]} + ${#COL[@]} + 1 ))
    ph=$(( ROWS - used )); (( ph < 6 )) && ph=6; (( ph > 18 )) && ph=18
    proc_panel "$COLS" "$ph"
    FR=("${HL[@]}" "${COL[@]}")
  fi
}

HDR_MODE=0; CKEY=""; CCAND=""
render() {
  local ROWS COLS two=0 key c a b found=0 i n now out hint ft hl cp
  local -a cands lines
  ROWS=$(tput lines); COLS=$(( $(tput cols) - 1 ))

  if (( COLS < 36 || ROWS < 8 )); then
    printf '\e[H\e[J%s' "Terminal too small (need 36x8+, now $(( COLS + 1 ))x${ROWS})"
    return
  fi
  (( COLS >= 100 )) && two=1

  # candidates, richest first: "<header level> <compact>"
  case $HDR_MODE in
    0) cands=("2 0" "2 1" "1 0" "1 1" "0 0" "0 1") ;;
    1) cands=("2 0" "2 1" "0 1") ;;
    2) cands=("0 0" "0 1") ;;
  esac

  key="$ROWS,$COLS,$HDR_MODE,${#GPU_REC[@]}"
  if [[ $key == "$CKEY" ]]; then                                  # same size as last frame: reuse choice
    read -r a b <<< "$CCAND"; build_frame "$a" "$b"
    (( ${#FR[@]} + 1 <= ROWS )) && found=1
  fi
  if (( ! found )); then
    for c in "${cands[@]}"; do
      read -r a b <<< "$c"
      (( a == 2 && COLS < 60 )) && continue                       # logo box needs 60+ columns
      build_frame "$a" "$b"; CCAND=$c
      (( ${#FR[@]} + 1 <= ROWS )) && break
    done
    CKEY=$key
  fi

  read -r hl cp <<< "$CCAND"
  case $HDR_MODE in
    0) hint="header: auto"; (( hl < 2 )) && hint+=" (no room for logo)"; (( cp )) && hint+=" · compact" ;;
    1) hint="header: on";   (( cp )) && hint+=" · compact" ;;
    2) hint="header: off";  (( cp )) && hint+=" · compact" ;;
  esac
  printf -v now '%(%H:%M:%S)T' -1
  ft=" ${SYS} ${KERNEL} │ ${now} │ q quit · h ${hint}"

  n=${#FR[@]}; (( n > ROWS - 1 )) && n=$(( ROWS - 1 ))            # always keep the footer visible
  lines=("${FR[@]:0:$n}" "${DIM}${GRN}${ft:0:$COLS}${C0}")
  out=$'\e[H'
  for ((i=0; i<${#lines[@]}; i++)); do
    out+="${lines[i]}"$'\e[K'
    (( i < ${#lines[@]} - 1 )) && out+=$'\n'
  done
  out+=$'\e[J'
  printf '%s' "$out"
}

# ---------- main ----------
now_us; LAST=$NOW
sample_cpu; sample_mem; sample_net 0; sample_procs 1000000
sample_freq; sample_temp; sample_disk; sample_gpu
sleep 0.3

INTERVAL_US=$(awk "BEGIN{printf \"%d\", $INTERVAL * 1000000}")
(( INTERVAL_US < 100000 )) && INTERVAL_US=100000
QUIT=0
while (( ! QUIT )); do
  now_us; el=$(( NOW - LAST ))
  if (( el >= 200000 )); then
    sample_cpu; sample_mem; sample_net "$el"; sample_procs "$el"
    sample_freq; sample_temp; sample_disk; sample_gpu
    LAST=$NOW
  fi
  render
  # wait for the next tick in 0.1s slices so keys and window resizes react instantly
  now_us; deadline=$(( NOW + INTERVAL_US ))
  while :; do
    read -rsn1 -t 0.1 key; rc=$?
    if (( rc == 0 )); then
      case $key in
        q|Q) QUIT=1 ;;
        h|H) HDR_MODE=$(( (HDR_MODE + 1) % 3 )) ;;
      esac
      break
    elif (( rc <= 128 )); then
      sleep 0.1                                   # stdin closed / not a tty
    fi
    (( RESIZED )) && { RESIZED=0; break; }
    now_us; (( NOW >= deadline )) && break
  done
done
