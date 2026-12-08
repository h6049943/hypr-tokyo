#!/usr/bin/env bash
# VERSION v5-themes-notifcenter  (check with: grep -m1 "^# VERSION" ~/Downloads/hypr-tokyo.sh)
# ============================================================
#  Hyprland rice  |  Tokyo Night only  |  scale ~110%
#  Hyprland (Lua) + Waybar + Mako + Rofi + hyprlock    (scale ~110%)
#  kitty + fish + starship + fastfetch + btop + cava
#  Nautilus (no GNOME desktop) + VS Code + Firefox
#  Window management: dwindle/master, groups, scratchpad, rules
#
#  Works on a fresh Arch that only has Hyprland + kitty + Firefox:
#  it updates the system and installs everything else.
#  Run inside Hyprland as a normal user (not root):
#      bash hypr-tokyo.sh
# ============================================================
set -uo pipefail

CFG="$HOME/.config"
BIN="$HOME/.local/bin"
FAILED=()
VERSION="v7-clean"

# ---------------- Tokyo Night ----------------
BG=1a1b26; BG_DARK=16161e; SURFACE=24283b; FG=c0caf5; MUTED=565f89; BORDER_INACTIVE=292e42
BLUE=7aa2f7; PURPLE=bb9af7; CYAN=7dcfff; GREEN=9ece6a; RED=f7768e; ORANGE=ff9e64; YELLOW=e0af68

rgb() { printf '%d,%d,%d' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }
tc()  { printf '38;2;%d;%d;%d' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }
have() { command -v "$1" >/dev/null 2>&1; }

# ------------------------------------------------------------
# 0) Backup
# ------------------------------------------------------------
BK="$HOME/.config-backup-$(date +%F_%H-%M)"
for d in hypr waybar mako rofi kitty fish btop cava fastfetch gtk-3.0 gtk-4.0 starship.toml; do
  if [ -e "$CFG/$d" ]; then mkdir -p "$BK" && cp -r "$CFG/$d" "$BK/"; fi
done
[ -d "$BK" ] && echo "==> Old configs saved in $BK"

mkdir -p "$CFG"/{hypr,waybar,mako,rofi,kitty,fish,btop/themes,cava,fastfetch,gtk-3.0,gtk-4.0} "$BIN" \
         "$HOME/Pictures/Wallpapers" "$HOME/Pictures/Screenshots"

# ------------------------------------------------------------
# 1) Packages
# ------------------------------------------------------------
if [ -z "${SKIP_INSTALL:-}" ]; then
  # ---- 1a) internet + full system update (a fresh Arch needs this first) ----
  echo "==> Checking the internet"
  if ! ping -c1 -W3 archlinux.org >/dev/null 2>&1; then
    echo "No internet. Connect first (nmtui for Wi-Fi) and run the script again."
    exit 1
  fi
  echo "==> Updating the system (pacman -Syu)"
  sudo pacman -Syu --noconfirm || FAILED+=("system update (pacman -Syu)")

  # ---- 1b) the essentials a minimal Arch does not have ----
  echo "==> Essentials (tools, audio, firmware, Qt/Wayland)"
  ESSENTIALS=(
    base-devel git curl wget unzip zip p7zip
    man-db man-pages nano htop bash-completion
    pciutils usbutils xdg-user-dirs
    pipewire-alsa sof-firmware alsa-utils upower
    qt5-wayland qt6-wayland
  )
  for p in "${ESSENTIALS[@]}"; do
    sudo pacman -S --needed --noconfirm "$p" || FAILED+=("$p")
  done
  have xdg-user-dirs-update && xdg-user-dirs-update

  # ---- 1c) graphics drivers for YOUR GPU (video acceleration in Firefox, smooth Hyprland) ----
  gpu=$(lspci 2>/dev/null | grep -Ei 'vga|3d|display')
  GPU_PKGS=(mesa)
  case "$gpu" in
    *AMD*|*ATI*|*Radeon*) GPU_PKGS+=(vulkan-radeon libva-mesa-driver) ;;
    *Intel*)              GPU_PKGS+=(vulkan-intel intel-media-driver) ;;
    *NVIDIA*)             FAILED+=("NVIDIA GPU: install the driver yourself (nvidia-open + nvidia-utils) and read the Hyprland wiki NVIDIA page") ;;
  esac
  for p in "${GPU_PKGS[@]}"; do
    sudo pacman -S --needed --noconfirm "$p" || FAILED+=("$p")
  done
  # CPU microcode tip (needs a bootloader config refresh, so we only remind you)
  if grep -q AuthenticAMD /proc/cpuinfo && ! pacman -Q amd-ucode >/dev/null 2>&1; then
    FAILED+=("tip: sudo pacman -S amd-ucode, then update your bootloader (GRUB: sudo grub-mkconfig -o /boot/grub/grub.cfg)")
  elif grep -q GenuineIntel /proc/cpuinfo && ! pacman -Q intel-ucode >/dev/null 2>&1; then
    FAILED+=("tip: sudo pacman -S intel-ucode, then update your bootloader (GRUB: sudo grub-mkconfig -o /boot/grub/grub.cfg)")
  fi

  echo "==> Desktop packages (one by one: a failure won't stop the rest)"
  PKGS=(
    hyprland hyprlock hypridle hyprsunset waybar mako rofi
    kitty fish starship fastfetch cava btop
    jq libnotify qt6ct nwg-look dconf
    hyprpolkitagent hyprpicker xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-utils
    pipewire pipewire-pulse wireplumber pavucontrol
    grim slurp satty wl-clipboard cliphist brightnessctl playerctl
    power-profiles-daemon bluez bluez-utils networkmanager
    ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji papirus-icon-theme
    eza bat fzf zoxide ripgrep fd git github-cli unzip libpulse curl
    firefox
    thunar thunar-archive-plugin thunar-volman tumbler ffmpegthumbnailer
    gvfs file-roller adw-gtk-theme
    mpv
  )
  for p in "${PKGS[@]}"; do
    sudo pacman -S --needed --noconfirm "$p" || FAILED+=("$p")
  done
  # not wanted: LibreOffice and Nautilus (Thunar is the only file manager)
  for lo in libreoffice-fresh-fr libreoffice-fresh libreoffice-still hunspell-fr hunspell-en_us nautilus sushi; do
    pacman -Qq "$lo" >/dev/null 2>&1 && sudo pacman -Rns --noconfirm "$lo" || true
  done
  # wallpaper daemon (swww was renamed awww)
  sudo pacman -S --needed --noconfirm swww 2>/dev/null \
    || sudo pacman -S --needed --noconfirm awww 2>/dev/null \
    || NEED_AUR_WALL=1

  echo "==> AUR (yay first if missing)"
  if ! have yay; then
    sudo pacman -S --needed --noconfirm base-devel git
    YTMP=$(mktemp -d)
    if git clone https://aur.archlinux.org/yay-bin.git "$YTMP/yay-bin"; then
      (cd "$YTMP/yay-bin" && makepkg -si --noconfirm) || FAILED+=("yay")
    else
      FAILED+=("yay (clone failed)")
    fi
  fi
  if have yay; then
    AUR=(visual-studio-code-bin bibata-cursor-theme eww)
    [ -n "${NEED_AUR_WALL:-}" ] && AUR+=(swww)
    for p in "${AUR[@]}"; do
      yay -S --needed --noconfirm "$p" || FAILED+=("$p (AUR)")
    done
  fi

  sudo systemctl enable --now NetworkManager bluetooth power-profiles-daemon
  # faster boot: do not wait for the network before the desktop starts
  sudo systemctl disable NetworkManager-wait-online.service >/dev/null 2>&1 || true
  sudo systemctl enable --now fstrim.timer >/dev/null 2>&1 || true
  systemctl --user enable --now pipewire pipewire-pulse wireplumber >/dev/null 2>&1 || true

  # login screen: keep the one you already have (SDDM, Plasma Login Manager...)
  if [ -e /etc/systemd/system/display-manager.service ]; then
    echo "==> Login manager already set: $(readlink -f /etc/systemd/system/display-manager.service)"
  else
    sudo pacman -S --needed --noconfirm sddm && sudo systemctl enable sddm || FAILED+=("sddm")
  fi

  # default shell = fish (only if it is not already)
  if [ "$(basename "$(getent passwd "$USER" | cut -d: -f7)")" != "fish" ]; then
    chsh -s /usr/bin/fish || FAILED+=("chsh: run  chsh -s /usr/bin/fish  yourself")
  fi
fi

# ------------------------------------------------------------
# 2) Monitors: scale ~110%
#    Hyprland needs a scale that divides your resolution evenly, so the
#    script picks the closest valid value to 1.10 for each monitor.
# ------------------------------------------------------------
SCALE_TARGET=1.10
best_scale() {  # width height -> closest "clean" scale to SCALE_TARGET
  awk -v w="$1" -v h="$2" -v t="$SCALE_TARGET" '
    function gcd(a,b){ while(b){ x=a%b; a=b; b=x } return a }
    BEGIN{ g=gcd(w,h); k=int(g/t+0.5); if(k<1) k=1; printf "%.6f", g/k }'
}
MON_LUA="$CFG/hypr/monitors.lua"
echo "-- scale ~110% (generated by the installer; edit if your monitor changes)" > "$MON_LUA"
mons=""
if have hyprctl && have jq; then
  mons=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | "\(.name) \(.width) \(.height)"' 2>/dev/null)
fi
if [ -n "$mons" ]; then
  i=0
  while read -r n w h; do
    [ -z "$n" ] && continue
    sc=$(best_scale "$w" "$h")
    if [ "$i" -eq 0 ]; then pos="0x0"; else pos="auto-right"; fi
    echo "hl.monitor({ output = \"$n\", mode = \"preferred\", position = \"$pos\", scale = $sc })" >> "$MON_LUA"
    i=$((i + 1))
  done <<<"$mons"
else
  echo 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1.1 })' >> "$MON_LUA"
  FAILED+=("monitors.lua: run this installer inside Hyprland, or put your monitor name in ~/.config/hypr/monitors.lua (see: hyprctl monitors)")
fi

# ------------------------------------------------------------
# 3) Hyprland config (Lua)
# ------------------------------------------------------------
cat > "$CFG/hypr/hyprland.lua" <<'LUA'
-- Hyprland config (Lua) | Tokyo Night | Hyprland-style tiling
local mod = "SUPER"

-- Tokyo Night
local radius = 10   -- window corner radius (0 = sharp corners)
local C = {
  bg       = "rgb(1a1b26)",
  inactive = "rgba(414868aa)",
  -- gradient border: blue -> purple -> cyan (static = fast)
  accent   = { colors = { "rgba(7aa2f7ff)", "rgba(bb9af7ff)", "rgba(7dcfffff)" }, angle = 45 },
}

-- Monitors: scale ~110% (generated by the installer)
require("monitors")

-- Environment
hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Autostart
hl.on("hyprland.start", function()
  -- first: everything you see
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
  hl.exec_cmd("hyprctl setcursor Bibata-Modern-Ice 24")
  hl.exec_cmd("~/.local/bin/wallpaper-slideshow")
  hl.exec_cmd("waybar")
  hl.exec_cmd("mako")
  hl.exec_cmd("eww daemon")
  hl.exec_cmd("hypridle")
  -- a little later, at low priority (keeps the login fast)
  hl.exec_cmd("sh -c 'systemctl --user start hyprpolkitagent || /usr/lib/polkit-kde-authentication-agent-1'")
  hl.exec_cmd("sh -c 'sleep 3; wl-paste --type text --watch cliphist store'")
  hl.exec_cmd("sh -c 'sleep 3; wl-paste --type image --watch cliphist store'")
  hl.exec_cmd("sh -c 'sleep 5; hyprsunset'")
  hl.exec_cmd("sh -c 'sleep 8; nice -n 15 ~/.local/bin/qs-state --refresh'")
end)

-- Look: sharp corners, accent border, light blur
hl.config({
  general = {
    gaps_in = 5,
    gaps_out = 12,
    border_size = 2,
    col = { active_border = C.accent, inactive_border = C.inactive },
    layout = "dwindle",
    resize_on_border = true,
  },
  decoration = {
    rounding = radius,
    active_opacity = 1.0,
    inactive_opacity = 1.0,
    blur = { enabled = true, size = 6, passes = 2, xray = true },
    shadow = {
      enabled = true,
      range = 14,
      render_power = 3,
      color = "rgba(00000070)",
      color_inactive = "rgba(00000030)",
    },
  },
  dwindle = { preserve_split = true, force_split = 2 },
  input = {
    kb_layout = "us,ara",
    kb_options = "grp:alt_shift_toggle",
    follow_mouse = 1,
    touchpad = { natural_scroll = true },
  },
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    force_default_wallpaper = 0,
    background_color = C.bg,
  },
})

-- Animations: short and snappy (fast + light on GPU/CPU). No rotating border.
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1},   {0.32, 1} } })
hl.curve("linear",       { type = "bezier", points = { {0, 0},      {1, 1} } })
hl.curve("quick",        { type = "bezier", points = { {0.15, 0},   {0.1, 1} } })

hl.animation({ leaf = "global",      enabled = true, speed = 6,   bezier = "easeOutQuint" })
hl.animation({ leaf = "border",      enabled = true, speed = 3,   bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",     enabled = true, speed = 2.4, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 2.2, bezier = "easeOutQuint", style = "popin 90%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 1.2, bezier = "linear",       style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.2, bezier = "easeOutQuint" })
hl.animation({ leaf = "fade",        enabled = true, speed = 1.6, bezier = "quick" })
-- layers (bar, launcher, panels): no animation = they appear instantly
hl.animation({ leaf = "layers",      enabled = false })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 1.8, bezier = "easeOutQuint", style = "slidefade 8%" })

-- Layer rules: slide/pop in. Blur only on short-lived popups (the bar is static: no blur = cheaper)
hl.layer_rule({ name = "notif-blur", match = { namespace = "notifications" }, blur = true, ignore_alpha = 0.2 })

-- ============ WINDOW MANAGEMENT (many windows) ============

-- Workspaces 1-5 always exist (so the bar always shows them)
for i = 1, 5 do
  hl.workspace_rule({ workspace = tostring(i), persistent = true })
end

-- Rules: dialogs and small tools float, centered
hl.window_rule({ name = "no-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
  name = "float-tools",
  match = { class = "^(pavucontrol|nm-connection-editor|blueman-manager|org.pulseaudio.pavucontrol|polkit-kde-authentication-agent-1)$" },
  float = true, center = true, size = "900 600",
})
hl.window_rule({
  name = "float-file-dialogs",
  match = { title = "^(Open File|Save File|Save As|Open Folder|Choose .*|Select .*|File Upload.*)$" },
  float = true, center = true, size = "900 600",
})
hl.window_rule({
  name = "pip",
  match = { title = "^(Picture-in-Picture)$" },
  float = true, pin = true, size = "480 270",
})

hl.window_rule({
  name = "btop-float",
  match = { class = "^btop-float$" },
  float = true, center = true, size = "980 600",
})

-- ---- Apps ----
hl.bind(mod .. " + Return", hl.dsp.exec_cmd("kitty --single-instance"))
-- tap Super alone = launcher (tap again = close). Super+Space still works too.
hl.bind("SUPER + Super_L", hl.dsp.exec_cmd("~/.local/bin/launcher"), { release = true })
hl.bind(mod .. " + Space", hl.dsp.exec_cmd("~/.local/bin/launcher"))
hl.bind(mod .. " + B", hl.dsp.exec_cmd("firefox"))
hl.bind(mod .. " + E", hl.dsp.exec_cmd("thunar"))
hl.bind(mod .. " + C", hl.dsp.exec_cmd("~/.local/bin/clipboard-menu"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("~/.local/bin/screenshot"))
hl.bind(mod .. " + Escape", hl.dsp.exec_cmd("~/.local/bin/eww-toggle power"))
hl.bind(mod .. " + L", hl.dsp.exec_cmd("hyprlock"))
hl.bind(mod .. " + I", hl.dsp.exec_cmd("~/.local/bin/eww-toggle quick"))
hl.bind(mod .. " + SHIFT + I", hl.dsp.exec_cmd("~/.local/bin/quick-settings"))
hl.bind(mod .. " + SHIFT + Escape", hl.dsp.exec_cmd("~/.local/bin/system-menu"))
hl.bind(mod .. " + ALT + C", hl.dsp.exec_cmd("~/.local/bin/eww-toggle calendar"))
hl.bind(mod .. " + SHIFT + T", hl.dsp.exec_cmd("pkill -x rofi || rofi -show themes"))
hl.bind(mod .. " + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"))
hl.bind(mod .. " + ALT + M", hl.dsp.exec_cmd("~/.local/bin/music-widget"))

-- ---- Windows ----
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + P", hl.dsp.window.pseudo({ action = "toggle" }))
hl.bind(mod .. " + J", hl.dsp.layout("togglesplit"))

-- focus / move / resize
hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))
hl.bind(mod .. " + ALT + left",  hl.dsp.window.resize({ x = -40, y = 0 }), { repeating = true })
hl.bind(mod .. " + ALT + right", hl.dsp.window.resize({ x = 40, y = 0 }),  { repeating = true })
hl.bind(mod .. " + ALT + up",    hl.dsp.window.resize({ x = 0, y = -40 }), { repeating = true })
hl.bind(mod .. " + ALT + down",  hl.dsp.window.resize({ x = 0, y = 40 }),  { repeating = true })

-- cycle through all windows (great when many are open)
hl.bind("ALT + Tab", hl.dsp.window.cycle_next({ next = true }))
hl.bind("ALT + SHIFT + Tab", hl.dsp.window.cycle_next({ next = false }))

-- groups = tabbed windows (stack many windows into one tile)
hl.bind(mod .. " + G", hl.dsp.group.toggle())
hl.bind(mod .. " + Tab", hl.dsp.group.next())
hl.bind(mod .. " + SHIFT + Tab", hl.dsp.group.prev())

-- scratchpad (hidden workspace): SUPER+S show/hide, SUPER+ALT+S send window there
hl.bind(mod .. " + S", hl.dsp.workspace.toggle_special("scratch"))
hl.bind(mod .. " + ALT + S", hl.dsp.window.move({ workspace = "special:scratch" }))

-- performance mode: SUPER+SHIFT+P turns animations, blur and shadows off/on
local perf = false
hl.bind(mod .. " + SHIFT + P", function()
  perf = not perf
  hl.config({
    animations = { enabled = not perf },
    decoration = { blur = { enabled = not perf }, shadow = { enabled = not perf } },
  })
  hl.notification.create({ text = perf and "Performance mode ON" or "Performance mode OFF", duration = 1500, icon = "info" })
end)

-- switch layout dwindle <-> master
local layout = "dwindle"
hl.bind(mod .. " + M", function()
  layout = (layout == "dwindle") and "master" or "dwindle"
  hl.config({ general = { layout = layout } })
  hl.notification.create({ text = "Layout: " .. layout, duration = 1500, icon = "info" })
end)

-- mouse: SUPER+drag = move, SUPER+right-drag = resize
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- ---- Workspaces ----
for i = 1, 9 do
  hl.bind(mod .. " + " .. i, hl.dsp.focus({ workspace = i }))
  hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end
hl.bind(mod .. " + CTRL + right", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + CTRL + left",  hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- ---- Volume, brightness, media ----
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
LUA

cat > "$CFG/hypr/hypridle.conf" <<'EOF'
general {
    lock_cmd = pidof hyprlock || hyprlock
    before_sleep_cmd = loginctl lock-session
    after_sleep_cmd = hyprctl dispatch dpms on
}

listener {
    timeout = 300
    on-timeout = loginctl lock-session
}

listener {
    timeout = 330
    on-timeout = hyprctl dispatch dpms off
    on-resume = hyprctl dispatch dpms on
}

listener {
    timeout = 900
    on-timeout = systemctl suspend
}
EOF

cat > "$CFG/hypr/hyprlock.conf" <<'EOF'
source = ~/.config/hypr/hyprlock-colors.conf

general {
    hide_cursor = true
    ignore_empty_input = true
}

# blurred screenshot of your desktop as the background
background {
    monitor =
    path = screenshot
    blur_passes = 3
    blur_size = 7
    brightness = 0.65
    vibrancy = 0.15
}

# hours (big, stacked like a phone lock screen)
label {
    monitor =
    text = cmd[update:1000] echo "$(date +%H)"
    color = $accent
    font_size = 170
    font_family = JetBrainsMono Nerd Font Bold
    position = 0, 250
    halign = center
    valign = center
}

# minutes
label {
    monitor =
    text = cmd[update:1000] echo "$(date +%M)"
    color = $accent
    font_size = 170
    font_family = JetBrainsMono Nerd Font Bold
    position = 0, 60
    halign = center
    valign = center
}

# day name
label {
    monitor =
    text = cmd[update:60000] echo "$(date '+%A')"
    color = $accent
    font_size = 30
    font_family = JetBrainsMono Nerd Font Bold
    position = 0, -75
    halign = center
    valign = center
}

# date
label {
    monitor =
    text = cmd[update:60000] echo "$(date '+%d %b')"
    color = $fg
    font_size = 20
    font_family = JetBrainsMono Nerd Font
    position = 0, -115
    halign = center
    valign = center
}

# user name
label {
    monitor =
    text = $USER
    color = $fg
    font_size = 18
    font_family = JetBrainsMono Nerd Font
    position = 0, -250
    halign = center
    valign = center
}

# pill-shaped password field
input-field {
    monitor =
    size = 320, 54
    rounding = -1
    outline_thickness = 1
    dots_size = 0.25
    dots_spacing = 0.4
    dots_center = true
    fade_on_empty = false
    outer_color = rgba(7aa2f759)
    inner_color = rgba(0000003a)
    font_color = $fg
    check_color = $green
    fail_color = $red
    fail_text =
    placeholder_text = <span foreground="##c0caf5">●</span>
    position = 0, -320
    halign = center
    valign = center
}
EOF

cat > "$CFG/hypr/hyprlock-colors.conf" <<EOF
\$bg = rgb($BG)
\$bgdark = rgb($BG_DARK)
\$fg = rgb($FG)
\$accent = rgb($BLUE)
\$green = rgb($GREEN)
\$red = rgb($RED)
\$muted = rgb($MUTED)
\$surface = rgb($SURFACE)
EOF

cat > "$CFG/hypr/hyprsunset.conf" <<'EOF'
profile {
    time = 7:00
    identity = true
}

profile {
    time = 20:00
    temperature = 4000
    gamma = 0.95
}
EOF

# ------------------------------------------------------------
# 4) Waybar (floating, flat)
# ------------------------------------------------------------
CPU_MODEL=$(lscpu 2>/dev/null | sed -n 's/^Model name:[[:space:]]*//p' | head -1 | tr -d '"\\')
[ -n "$CPU_MODEL" ] || CPU_MODEL="CPU"
cat > "$CFG/waybar/config.jsonc" <<EOF
{
  "layer": "top",
  "position": "top",
  "height": 34,
  "margin-top": 8,
  "margin-left": 10,
  "margin-right": 10,
  "spacing": 0,

  "modules-left": ["custom/arch", "hyprland/workspaces", "hyprland/window"],
  "modules-center": ["clock"],
  "modules-right": [
    "cpu", "memory", "temperature",
    "pulseaudio", "backlight",
    "power-profiles-daemon", "battery", "group/sys", "tray", "custom/power"
  ],

  "hyprland/workspaces": {
    "format": "{id}",
    "on-click": "activate",
    "persistent-workspaces": { "*": 5 }
  },

  "hyprland/window": {
    "format": "{title}",
    "max-length": 40,
    "separate-outputs": true
  },

  "clock": {
    "format": "{:%H:%M  ·  %a %d %b}",
    "tooltip": false,
    "on-click": "$BIN/eww-toggle calendar"
  },

  "mpris": {
    "format": "\uf001  {title}",
    "format-paused": "\uf001  {title}",
    "max-length": 35,
    "on-click": "$BIN/music-widget",
    "on-click-right": "playerctl play-pause",
    "on-scroll-up": "playerctl next",
    "on-scroll-down": "playerctl previous"
  },

  "cpu": {
    "format": "\uf2db  {usage}%",
    "interval": 3,
    "tooltip": true,
    "tooltip-format": "$CPU_MODEL\nUsage  {usage}%\nSpeed  {avg_frequency} GHz\nLoad   {load}",
    "on-click": "$BIN/btop-float"
  },
  "memory": {
    "format": "RAM {percentage}%",
    "interval": 10,
    "tooltip": true,
    "tooltip-format": "RAM   {used:0.1f} / {total:0.1f} GiB\nFree  {avail:0.1f} GiB\nSwap  {swapUsed:0.1f} / {swapTotal:0.1f} GiB",
    "on-click": "$BIN/btop-float"
  },
  "temperature": {
    "critical-threshold": 80,
    "format": "\uf2c9  {temperatureC}°",
    "interval": 10,
    "tooltip": false,
    "on-click": "$BIN/btop-float"
  },

  "pulseaudio": {
    "format": "{icon}  {volume}%",
    "format-muted": "\uf026  mute",
    "format-icons": { "default": ["\uf026", "\uf027", "\uf028"] },
    "on-click": "$BIN/eww-toggle quick",
    "tooltip": false,
    "on-click-right": "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",
    "scroll-step": 5
  },

  "backlight": {
    "format": "\uf185  {percent}%",
    "tooltip": false,
    "on-click": "$BIN/eww-toggle quick",
    "on-scroll-up": "brightnessctl set 5%+",
    "on-scroll-down": "brightnessctl set 5%-"
  },

  "custom/arch": {
    "format": "\uf303",
    "tooltip": false,
    "on-click": "$BIN/launcher"
  },

  "group/sys": {
    "orientation": "horizontal",
    "modules": ["network", "bluetooth"]
  },

  "bluetooth": {
    "format": "\uf293",
    "format-connected": "\uf293",
    "format-disabled": "\uf293",
    "format-off": "\uf293",
    "tooltip": false,
    "on-click": "$BIN/eww-toggle quick"
  },

  "network": {
    "format-wifi": "\uf1eb",
    "format-ethernet": "\uf0ac",
    "format-disconnected": "\uf071",
    "tooltip": false,
    "on-click": "$BIN/eww-toggle quick"
  },

  "power-profiles-daemon": {
    "format": "{icon}",
    "tooltip-format": "Power profile: {profile}",
    "format-icons": {
      "performance": "\uf0e7",
      "balanced": "\uf24e",
      "power-saver": "\uf06c"
    }
  },

  "battery": {
    "states": { "warning": 25, "critical": 12 },
    "format": "{icon}  {capacity}%",
    "format-charging": "\uf0e7  {capacity}%",
    "format-plugged": "\uf1e6  {capacity}%",
    "format-icons": ["\uf244", "\uf243", "\uf242", "\uf241", "\uf240"],
    "tooltip": false,
    "on-click": "$BIN/bar-popup battery"
  },

  "tray": { "icon-size": 18, "spacing": 10, "ignore-list": ["nm-applet", "blueman", "blueman-applet"] },

  "custom/power": {
    "format": "\uf011",
    "tooltip": false,
    "on-click": "$BIN/eww-toggle power"
  }
}
EOF

cat > "$CFG/waybar/style.css" <<'EOF'
@define-color bg #1a1b26;
@define-color bgdark #16161e;
@define-color surface #24283b;
@define-color fg #c0caf5;
@define-color muted #565f89;
@define-color blue #7aa2f7;
@define-color purple #bb9af7;
@define-color cyan #7dcfff;
@define-color green #9ece6a;
@define-color red #f7768e;
@define-color orange #ff9e64;
@define-color yellow #e0af68;

* {
  font-family: "JetBrainsMono Nerd Font";
  font-size: 13px;
  border: none;
  border-radius: 0;
  min-height: 0;
}

/* the bar: frosted, rounded, accent border */
window#waybar {
  background: alpha(@bg, 0.86);
  color: @fg;
  border: 2px solid alpha(@blue, 0.9);
  border-radius: 14px;
}

/* workspaces */
#workspaces { margin: 4px 4px; }
#workspaces button {
  padding: 0 12px;
  margin: 0 2px;
  color: @muted;
  background: transparent;
  border-radius: 10px;
  transition: all 220ms cubic-bezier(0.22, 1, 0.36, 1);
}
#workspaces button.active { background: @blue; color: @bg; }
#workspaces button.urgent { background: @red; color: @bg; }
#workspaces button:hover { background: alpha(@surface, 0.95); color: @fg; box-shadow: none; text-shadow: none; }
#workspaces button.active:hover { background: @blue; color: @bg; }

#window { padding: 0 14px; color: @muted; }

#clock {
  font-weight: bold;
  color: @fg;
  padding: 0 16px;
  margin: 5px 0;
  background: alpha(@surface, 0.55);
  border-radius: 10px;
}

/* every module is a rounded pill (like GNOME quick settings) */
#mpris, #cpu, #memory, #temperature, #pulseaudio, #backlight,
#power-profiles-daemon, #battery, #tray, #sys {
  padding: 0 12px;
  margin: 5px 3px;
  background: alpha(@surface, 0.55);
  border-radius: 10px;
  transition: background 200ms ease;
}
#mpris:hover, #cpu:hover, #memory:hover, #temperature:hover, #pulseaudio:hover,
#backlight:hover, #bluetooth:hover, #network:hover, #power-profiles-daemon:hover,
#battery:hover, #clock:hover {
  background: alpha(@surface, 0.98);
}

/* Arch logo = launcher button */
#custom-arch {
  padding: 0 14px 0 10px;
  margin: 0;
  background: transparent;
  color: @blue;
  font-size: 20px;
  transition: color 200ms ease;
}
#custom-arch:hover { color: shade(@blue, 1.3); }

/* network + bluetooth icons share one pill (click = quick settings) */
#sys { padding: 0 6px; }
#sys #network, #sys #bluetooth { padding: 0 8px; margin: 0; background: transparent; }
#sys:hover { background: alpha(@surface, 0.98); }

#mpris                 { color: @purple; }
#cpu                   { color: @cyan; }
#memory                { color: @blue; }
#temperature           { color: @green; }
#temperature.critical  { color: @red; }
#pulseaudio            { color: @purple; }
#pulseaudio.muted      { color: @muted; }
#backlight             { color: @yellow; }
#bluetooth             { color: @blue; }
#bluetooth.disabled    { color: @muted; }
#network               { color: @cyan; }
#network.disconnected  { color: @red; }
#power-profiles-daemon { color: @orange; }
#battery               { color: @green; }
#battery.warning       { color: @orange; }
#battery.critical      { color: @red; }
#battery.charging      { color: @green; }

#custom-power {
  padding: 0 14px;
  margin: 5px 4px 5px 3px;
  background: @red;
  color: @bg;
  border-radius: 10px;
  transition: background 200ms ease;
}
#custom-power:hover { background: shade(@red, 1.15); }

tooltip {
  background: @bg;
  border: 1px solid @surface;
  border-radius: 10px;
}
tooltip label { color: @fg; }
EOF

# ------------------------------------------------------------
# 5) Mako (simple popups)
# ------------------------------------------------------------
cat > "$CFG/mako/config" <<EOF
# KDE Plasma / smartphone style notifications: dark rounded card, app name, bold title, soft body
font=JetBrainsMono Nerd Font 10
anchor=bottom-right
layer=overlay
width=360
height=200
margin=12
max-history=20
padding=14,16
border-size=1
border-radius=14
icons=1
max-icon-size=42
default-timeout=6000
ignore-timeout=0
group-by=app-name
max-visible=3
markup=1
format=<span size="small" foreground="#565f89">%a</span>\n<b>%s</b>\n%b
background-color=#0e0e14f6
text-color=#c0caf5
border-color=#292e42
progress-color=over #7aa2f740

[urgency=low]
default-timeout=4000

[urgency=high]
border-color=#f7768e
default-timeout=0

[mode=dnd]
invisible=1
EOF

# ------------------------------------------------------------
# 6) Helper scripts
# ------------------------------------------------------------
cat > "$BIN/wallpaper-slideshow" <<'SCRIPT'
#!/usr/bin/env bash
# Wallpaper: ONE image in ~/Pictures/Wallpapers = set it once and exit (costs nothing).
#            Several images = changes every 10 minutes.
DIR="$HOME/Pictures/Wallpapers"
INTERVAL=600
if command -v awww >/dev/null 2>&1; then W=awww; else W=swww; fi
pgrep -x "${W}-daemon" >/dev/null || { setsid "${W}-daemon" >/dev/null 2>&1 & }
# wait until the daemon answers (max ~3 s)
for _ in $(seq 1 30); do "$W" query >/dev/null 2>&1 && break; sleep 0.1; done
while true; do
  mapfile -d '' imgs < <(find "$DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print0 | sort -z)
  n=${#imgs[@]}
  if [ "$n" -eq 0 ]; then sleep 30; continue; fi
  if [ "$n" -eq 1 ]; then
    "$W" img "${imgs[0]}" --transition-type fade --transition-duration 0.6
    exit 0
  fi
  mapfile -d '' imgs < <(printf '%s\0' "${imgs[@]}" | shuf -z)
  for img in "${imgs[@]}"; do
    "$W" img "$img" --transition-type fade --transition-duration 1.2
    sleep "$INTERVAL"
  done
done
SCRIPT

cat > "$BIN/clipboard-menu" <<'SCRIPT'
#!/usr/bin/env bash
cliphist list | rofi -dmenu -i -p "Clipboard" | cliphist decode | wl-copy
SCRIPT

cat > "$BIN/bar-popup" <<'SCRIPT'
#!/usr/bin/env bash
# bar-popup <clock|cpu|ram|temp|volume|brightness|wifi|bluetooth|battery>
# Shows a notification right under the clicked widget (same x as the mouse).
kind="${1:-}"
MAKO="$HOME/.config/mako/config"
STATE="${XDG_RUNTIME_DIR:-/tmp}/bar-popup.state"
W=340

# Click again on the same widget = close the popup
now=$(date +%s)
if [ -f "$STATE" ]; then
  read -r last_kind last_ts < "$STATE"
  if [ "$last_kind" = "$kind" ] && [ $((now - ${last_ts:-0})) -lt 6 ]; then
    makoctl dismiss --all 2>/dev/null
    rm -f "$STATE"
    exit 0
  fi
fi
echo "$kind $now" > "$STATE"

# ---------- position: center the popup on the mouse x ----------
MCACHE="${XDG_RUNTIME_DIR:-/tmp}/bar-popup.mon"
if [ -f "$MCACHE" ] && [ $((now - $(stat -c %Y "$MCACHE" 2>/dev/null || echo 0))) -lt 300 ]; then
  read -r MX SW < "$MCACHE"
else
  MON=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[]|select(.focused)][0] | "\(.x|floor) \((.width/.scale)|floor)"' 2>/dev/null)
  read -r MX SW <<<"${MON:-0 1920}"
  echo "$MX $SW" > "$MCACHE"
fi
[[ "$MX" =~ ^-?[0-9]+$ ]] || MX=0
[[ "$SW" =~ ^[0-9]+$ ]] || SW=1920
cur=$(hyprctl cursorpos 2>/dev/null); CX=${cur%%,*}
[[ "$CX" =~ ^-?[0-9]+$ ]] || CX=$((MX + SW / 2))
ML=$(( CX - MX - W / 2 ))
(( ML < 10 )) && ML=10
(( ML > SW - W - 10 )) && ML=$(( SW - W - 10 ))

# ---------- helpers ----------
bar() {
  local p=${1:-0} n=12 f i s=""
  (( p > 100 )) && p=100; (( p < 0 )) && p=0
  f=$(( p * n / 100 ))
  for ((i = 0; i < n; i++)); do
    if (( i < f )); then s+="█"; else s+="░"; fi
  done
  printf '%s' "$s"
}

cpu_usage() {
  local _ u1 n1 s1 i1 w1 q1 sq1 u2 n2 s2 i2 w2 q2 sq2 t1 t2 d
  read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat
  sleep 0.15
  read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat
  t1=$((u1+n1+s1+i1+w1+q1+sq1)); t2=$((u2+n2+s2+i2+w2+q2+sq2))
  d=$((t2 - t1))
  (( d > 0 )) || { echo 0; return; }
  echo $(( 100 * (d - ((i2 + w2) - (i1 + w1))) / d ))
}

title=""; body=""; val=""; icon=""
case "$kind" in
  clock)
    title="$(date '+%A, %d %B %Y')"; icon="office-calendar"
    body="$(date '+%H:%M:%S')"$'\n\n'"$(cal 2>/dev/null | sed 's/.\x08//g')"
    ;;
  cpu)
    u=$(cpu_usage)
    title="CPU  ${u}%"; val="$u"; icon="utilities-system-monitor"
    top=$(ps -eo comm,%cpu --sort=-%cpu --no-headers | head -4 | awk '{printf "%-18s %5s%%\n",$1,$2}')
    body="$(bar "$u")"$'\n'"Load: $(cut -d' ' -f1-3 /proc/loadavg)"$'\n\n'"Top processes:"$'\n'"$top"
    ;;
  ram)
    read -r total used <<<"$(free -m | awk '/^Mem:/{print $2, $3}')"
    pct=$(( used * 100 / total ))
    title="RAM  ${pct}%"; val="$pct"; icon="utilities-system-monitor"
    top=$(ps -eo comm,%mem --sort=-%mem --no-headers | head -4 | awk '{printf "%-18s %5s%%\n",$1,$2}')
    body="$(bar "$pct")"$'\n'"$(awk -v u="$used" -v t="$total" 'BEGIN{printf "%.1f / %.1f GB", u/1024, t/1024}')"$'\n\n'"Top processes:"$'\n'"$top"
    ;;
  temp)
    f=""
    for h in /sys/class/hwmon/hwmon*; do
      case "$(cat "$h/name" 2>/dev/null)" in k10temp|coretemp|zenpower) f="$h/temp1_input"; break;; esac
    done
    [ -z "$f" ] && f=/sys/class/thermal/thermal_zone0/temp
    t=$(( $(cat "$f" 2>/dev/null || echo 0) / 1000 ))
    title="Temperature  ${t}°C"; val="$t"; icon="utilities-system-monitor"
    body="$(bar "$t")"$'\n'"CPU: ${t}°C"
    ;;
  volume)
    v=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
    pct=$(awk '{printf "%d", $2 * 100}' <<<"$v")
    m=""; grep -q MUTED <<<"$v" && m="  (muted)"
    dev=$(wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk -F'"' '/node.description/{print $2; exit}')
    title="Volume  ${pct}%${m}"; val="$pct"; icon="audio-volume-high"
    body="$(bar "$pct")"$'\n'"Output: ${dev:-unknown}"
    ;;
  brightness)
    pct=$(brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%')
    pct=${pct:-0}
    title="Brightness  ${pct}%"; val="$pct"; icon="display-brightness"
    body="$(bar "$pct")"
    ;;
  wifi)
    line=$(nmcli -t -f ACTIVE,SSID,SIGNAL,RATE dev wifi 2>/dev/null | grep '^yes' | head -1)
    if [ -z "$line" ]; then
      title="Wi-Fi"; body="Not connected"; icon="network-wireless-offline"
    else
      IFS=: read -r _ ssid sig rate <<<"$line"
      ip=$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | head -1)
      title="Wi-Fi  ${sig}%"; val="$sig"; icon="network-wireless"
      body="$(bar "$sig")"$'\n'"Network: $ssid"$'\n'"Speed: $rate"$'\n'"IP: ${ip:-none}"
    fi
    ;;
  bluetooth)
    if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
      devs=$(bluetoothctl devices Connected 2>/dev/null | cut -d' ' -f3-)
      title="Bluetooth  on"; icon="bluetooth"
      body="Connected:"$'\n'"${devs:-none}"
    else
      title="Bluetooth  off"; body="Turned off"; icon="bluetooth-disabled"
    fi
    ;;
  battery)
    B=$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -1)
    if [ -z "$B" ]; then
      title="Battery"; body="No battery found"
    else
      cap=$(cat "$B/capacity"); st=$(cat "$B/status")
      if [ -r "$B/power_now" ]; then
        pw=$(cat "$B/power_now"); en=$(cat "$B/energy_now"); ef=$(cat "$B/energy_full")
      else
        pw=$(cat "$B/current_now" 2>/dev/null || echo 0); en=$(cat "$B/charge_now" 2>/dev/null || echo 0); ef=$(cat "$B/charge_full" 2>/dev/null || echo 0)
      fi
      left=""
      if [ "${pw:-0}" -gt 0 ]; then
        case "$st" in
          Discharging) left=$(awk -v e="$en" -v p="$pw" 'BEGIN{h=e/p; printf "%dh %02dm left", h, (h-int(h))*60}');;
          Charging)    left=$(awk -v e="$en" -v f="$ef" -v p="$pw" 'BEGIN{h=(f-e)/p; printf "%dh %02dm to full", h, (h-int(h))*60}');;
        esac
      fi
      prof=$(powerprofilesctl get 2>/dev/null)
      title="Battery  ${cap}%"; val="$cap"; icon="battery"
      body="$(bar "$cap")"$'\n'"Status: $st"
      [ -n "$left" ] && body+=$'\n'"$left"
      [ -n "$prof" ] && body+=$'\n'"Power profile: $prof"
    fi
    ;;
  *)
    exit 0
    ;;
esac

# ---------- GNOME-like popup: real progress bar + icon ----------
if [ -n "$val" ]; then
  first=${body%%$'\n'*}
  case "$first" in
    █*|░*) body=${body#"$first"}; body=${body#$'\n'} ;;
  esac
fi
[ -z "$body" ] && body=" "
esc() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
title=$(printf '%s' "$title" | esc)
body=$(printf '%s' "$body" | esc)

# ---------- show it with mako, at the clicked position ----------
[ -f "$MAKO" ] || exit 1
if ! grep -qx "margin=48,0,0,$ML" "$MAKO" 2>/dev/null; then
  sed -i '/^# POPUP-BEGIN/,/^# POPUP-END/d' "$MAKO"
  cat >> "$MAKO" <<EOF
# POPUP-BEGIN
[app-name=wbpopup]
anchor=top-left
margin=48,0,0,$ML
width=$W
height=320
markup=1
default-timeout=6000
# POPUP-END
EOF
  makoctl reload 2>/dev/null
fi
args=(-a wbpopup -t 6000 -h string:x-canonical-private-synchronous:wbpopup)
[ -n "$val" ] && args+=(-h "int:value:$val")
[ -n "$icon" ] && args+=(-i "$icon")
notify-send "${args[@]}" "$title" "$body"
SCRIPT

cat > "$BIN/screenshot" <<'SCRIPT'
#!/usr/bin/env bash
mkdir -p "$HOME/Pictures/Screenshots"
grim -g "$(slurp)" - | satty --filename - --copy-command wl-copy \
  --output-filename "$HOME/Pictures/Screenshots/shot-$(date +%F_%H-%M-%S).png"
SCRIPT

# ---- Quick settings panel (Wi-Fi, Bluetooth, volume, brightness...) and music widget ----
cat > "$BIN/quick-settings" <<'SCRIPT'
#!/usr/bin/env bash
# quick-settings: GNOME-style quick settings panel (rofi, on demand: no daemon, no idle RAM/CPU)
# Keys: Up/Down move | Left/Right adjust (volume, brightness) | Enter select | Esc close
# Fast: all state queries run in PARALLEL, nothing triggers a Wi-Fi rescan.
THEME="$HOME/.config/rofi/quick.rasi"
C_ACC='#7aa2f7'; C_MUT='#565f89'; C_GRN='#9ece6a'; C_RED='#f7768e'; C_YEL='#e0af68'; C_CYA='#7dcfff'; C_PUR='#bb9af7'
I_WIFI=$'\xef\x87\xab'
I_WOFF=$'\xef\x81\xb1'
I_BT=$'\xef\x8a\x93'
I_VOL=$'\xef\x80\xa8'
I_MUTE=$'\xef\x80\xa6'
I_BRI=$'\xef\x86\x85'
I_PROF=$'\xef\x83\xa4'
I_MOON=$'\xef\x86\x86'
I_DND=$'\xef\x87\xb6'
I_HEAD=$'\xef\x80\xa5'
I_MUSIC=$'\xef\x80\x81'
I_PLAY=$'\xef\x81\x8b'
I_PAUSE=$'\xef\x81\x8c'
I_NEXT=$'\xef\x81\x91'
I_PREV=$'\xef\x81\x88'
I_SHUF=$'\xef\x81\xb4'
I_LOOP=$'\xef\x80\x9e'
I_BAT=$'\xef\x89\x80'

TMPD=$(mktemp -d); trap 'rm -rf "$TMPD"' EXIT

esc() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
bar() { local p=${1:-0} n=10 f i s=""; (( p>100 )) && p=100; (( p<0 )) && p=0
  f=$(( p*n/100 )); for ((i=0;i<n;i++)); do if (( i<f )); then s+="█"; else s+="░"; fi; done; printf '%s' "$s"; }
row() { printf "<span foreground='%s'>%s</span>   %s   <span foreground='%s'>%s</span>" "$1" "$2" "$3" "$C_MUT" "$4"; }

rofi_menu() {  # prompt  selected-row   (rows on stdin)   -> prints index, returns rofi exit code
  rofi -dmenu -i -no-custom -no-show-icons -markup-rows -format i -p "$1" -selected-row "${2:-0}" \
    -kb-move-char-back "Control+b" -kb-move-char-forward "Control+f" \
    -kb-custom-1 "Left" -kb-custom-2 "Right" \
    -mesg "${MSG:-}" -theme "$THEME"
}

# ---------- state collectors (each writes one small file) ----------
g_wifi()  { local on=off s=""
  [ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ] && on=on
  [ "$on" = on ] && s=$(nmcli -t -f TYPE,NAME connection show --active 2>/dev/null | awk -F: '$1 ~ /wireless/ {print $2; exit}')
  printf '%s\n%s\n' "$on" "$s" > "$TMPD/wifi"; }
g_bt()    { local on=off d=""
  if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then on=on; d=$(bluetoothctl devices Connected 2>/dev/null | head -1 | cut -d' ' -f3-); fi
  printf '%s\n%s\n' "$on" "$d" > "$TMPD/bt"; }
g_audio() { local v; v=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)
  local m=no; grep -q MUTED <<<"$v" && m=yes
  printf '%s\n%s\n' "$(awk '{printf "%d",$2*100}' <<<"$v")" "$m" > "$TMPD/audio"; }
g_bri()   { brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%' > "$TMPD/bri"; }
g_prof()  { { busctl --system get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null | cut -d'"' -f2; } > "$TMPD/prof"; }
g_misc()  { local n=off d=off
  pgrep -x hyprsunset >/dev/null && n=on
  makoctl mode 2>/dev/null | grep -qx dnd && d=on
  printf '%s\n%s\n%s\n' "$n" "$d" "$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -1)" > "$TMPD/misc"; }

load_av() { mapfile -t AU < "$TMPD/audio"; V=${AU[0]:-0}; MUTED=${AU[1]:-no}; B=$(cat "$TMPD/bri" 2>/dev/null); B=${B:-0}; }
refresh_all() {
  g_wifi & g_bt & g_audio & g_bri & g_prof & g_misc & wait
  mapfile -t WF < "$TMPD/wifi"; WIFI_ON=${WF[0]}; WIFI_SSID=${WF[1]}
  mapfile -t BT < "$TMPD/bt";   BT_ON=${BT[0]};   BT_DEV=${BT[1]}
  load_av
  PROF=$(cat "$TMPD/prof" 2>/dev/null)
  mapfile -t MI < "$TMPD/misc"; NIGHT=${MI[0]}; DND=${MI[1]}; BAT=${MI[2]}
}
refresh_fast() { g_audio & g_bri & wait; load_av; }

# ---------- sub menus ----------
wifi_menu() {
  while true; do
    local rows=() ssids=() line ssid sig sec on
    [ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ] && on=1 || on=0
    if [ "$on" = 1 ]; then rows+=("$(row "$C_RED" "$I_WOFF" "Turn Wi-Fi off" "")"); ssids+=("__toggle")
      while IFS= read -r line; do
        [ -z "$line" ] && continue
        IFS=: read -r ssid sig sec <<<"$line"
        [ -z "$ssid" ] && continue
        rows+=("$(row "$C_CYA" "$I_WIFI" "$(printf '%s' "$ssid" | esc)" "${sig}%  ${sec:+secured}")"); ssids+=("$ssid")
      done < <(nmcli -t -f SSID,SIGNAL,SECURITY dev wifi list --rescan no 2>/dev/null | sort -t: -k2 -nr | awk -F: '!seen[$1]++' | head -12)
    else rows+=("$(row "$C_GRN" "$I_WIFI" "Turn Wi-Fi on" "")"); ssids+=("__toggle"); fi
    MSG="Wi-Fi networks  ·  Enter connect  ·  Esc back"
    local idx; idx=$(printf '%s\n' "${rows[@]}" | rofi_menu "Wi-Fi" 0); local rc=$?
    [ "$rc" -ne 0 ] && return
    local pick="${ssids[$idx]}"
    if [ "$pick" = "__toggle" ]; then
      if [ "$on" = 1 ]; then nmcli radio wifi off; else nmcli radio wifi on; sleep 1.5; fi
    else
      if ! nmcli -w 15 dev wifi connect "$pick" >/dev/null 2>&1; then
        pw=$(printf '' | rofi -dmenu -password -no-show-icons -p "Password for $pick" -theme "$THEME")
        [ -n "$pw" ] && nmcli -w 20 dev wifi connect "$pick" password "$pw" >/dev/null 2>&1 \
          && notify-send -a quick -i network-wireless "Wi-Fi" "Connected to $pick" \
          || notify-send -a quick -i network-wireless-offline "Wi-Fi" "Could not connect to $pick"
      else notify-send -a quick -i network-wireless "Wi-Fi" "Connected to $pick"; fi
      return
    fi
  done
}

bt_menu() {
  while true; do
    local rows=() macs=() line mac name conn on
    bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && on=1 || on=0
    if [ "$on" = 1 ]; then rows+=("$(row "$C_RED" "$I_BT" "Turn Bluetooth off" "")"); macs+=("__toggle")
      conn=$(bluetoothctl devices Connected 2>/dev/null)
      while IFS= read -r line; do
        mac=${line#Device }; mac=${mac%% *}; name=${line#Device $mac }
        [ -z "$mac" ] && continue
        if grep -q "$mac" <<<"$conn"; then st="connected"; col="$C_GRN"; else st=""; col="$C_PUR"; fi
        rows+=("$(row "$col" "$I_BT" "$(printf '%s' "$name" | esc)" "$st")"); macs+=("$mac")
      done < <(bluetoothctl devices 2>/dev/null | head -10)
    else rows+=("$(row "$C_GRN" "$I_BT" "Turn Bluetooth on" "")"); macs+=("__toggle"); fi
    MSG="Bluetooth devices  ·  Enter connect/disconnect  ·  Esc back"
    local idx; idx=$(printf '%s\n' "${rows[@]}" | rofi_menu "Bluetooth" 0); local rc=$?
    [ "$rc" -ne 0 ] && return
    local pick="${macs[$idx]}"
    if [ "$pick" = "__toggle" ]; then
      if [ "$on" = 1 ]; then bluetoothctl power off >/dev/null; else bluetoothctl power on >/dev/null; sleep 1; fi
    else
      if grep -q "$pick" <<<"$conn"; then bluetoothctl disconnect "$pick" >/dev/null
      else bluetoothctl connect "$pick" >/dev/null 2>&1; fi
    fi
  done
}

out_menu() {
  local rows=() names=() cur name desc mark
  cur=$(pactl get-default-sink 2>/dev/null)
  while IFS=$'\t' read -r name desc; do
    [ -z "$name" ] && continue
    mark=""; [ "$name" = "$cur" ] && mark="active"
    rows+=("$(row "$C_YEL" "$I_HEAD" "$(printf '%s' "$desc" | esc)" "$mark")"); names+=("$name")
  done < <(pactl -f json list sinks 2>/dev/null | jq -r '.[] | "\(.name)\t\(.description)"')
  [ "${#rows[@]}" -eq 0 ] && return
  MSG="Sound output  ·  Enter select  ·  Esc back"
  local idx; idx=$(printf '%s\n' "${rows[@]}" | rofi_menu "Output" 0); local rc=$?
  [ "$rc" -eq 0 ] && pactl set-default-sink "${names[$idx]}"
}

# direct entry points used by the eww panel tiles
case "${1:-}" in
  wifi) wifi_menu; exit 0 ;;
  bt)   bt_menu;   exit 0 ;;
  out)  out_menu;  exit 0 ;;
esac

# ---------- fast state gathering (parallel, cached) ----------
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
g_net()  { nmcli -t -f TYPE,STATE,CONNECTION dev status 2>/dev/null | awk -F: '$1=="wifi"{print $2"\t"$3; exit}' > "$TMP/net"; }
g_bt()   { if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
             printf 'on\t%s\n' "$(bluetoothctl devices Connected 2>/dev/null | head -1 | cut -d' ' -f3-)"
           else printf 'off\t\n'; fi > "$TMP/bt"; }
g_vol()  { wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null > "$TMP/vol"; }
g_bri()  { brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%' > "$TMP/bri"; }
g_prof() { busctl --system get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null \
             | sed 's/^s "\(.*\)"$/\1/' > "$TMP/prof"
           [ -s "$TMP/prof" ] || powerprofilesctl get 2>/dev/null > "$TMP/prof"; }
g_misc() { if pgrep -x hyprsunset >/dev/null; then echo on; else echo off; fi > "$TMP/night"
           if makoctl mode 2>/dev/null | grep -qx dnd; then echo on; else echo off; fi > "$TMP/dnd"
           cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -1 > "$TMP/bat"; }
gather_all() { g_net & g_bt & g_vol & g_bri & g_prof & g_misc & wait; }

build() {
  rows=()
  local ns nc bs bd v p b pr
  IFS=$'\t' read -r ns nc < "$TMP/net" 2>/dev/null
  if [ -n "$ns" ] && [ "$ns" != "unavailable" ]; then
    rows+=("$(row "$C_CYA" "$I_WIFI" "Wi-Fi" "$(printf '%s' "${nc:-not connected}" | esc)")")
  else rows+=("$(row "$C_MUT" "$I_WOFF" "Wi-Fi" "off")"); fi

  IFS=$'\t' read -r bs bd < "$TMP/bt" 2>/dev/null
  if [ "$bs" = "on" ]; then rows+=("$(row "$C_ACC" "$I_BT" "Bluetooth" "$(printf '%s' "${bd:-on}" | esc)")")
  else rows+=("$(row "$C_MUT" "$I_BT" "Bluetooth" "off")"); fi

  v=$(cat "$TMP/vol" 2>/dev/null)
  if grep -q MUTED <<<"$v"; then rows+=("$(row "$C_MUT" "$I_MUTE" "Volume" "muted")")
  else p=$(awk '{printf "%d",$2*100}' <<<"$v"); rows+=("$(row "$C_PUR" "$I_VOL" "Volume" "$(bar "${p:-0}") ${p:-0}%")"); fi

  b=$(cat "$TMP/bri" 2>/dev/null); rows+=("$(row "$C_YEL" "$I_BRI" "Brightness" "$(bar "${b:-0}") ${b:-0}%")")
  pr=$(cat "$TMP/prof" 2>/dev/null); rows+=("$(row "$C_GRN" "$I_PROF" "Power mode" "${pr:-n/a}")")
  if [ "$(cat "$TMP/night")" = on ]; then rows+=("$(row "$C_YEL" "$I_MOON" "Night light" "on")"); else rows+=("$(row "$C_MUT" "$I_MOON" "Night light" "off")"); fi
  if [ "$(cat "$TMP/dnd")" = on ]; then rows+=("$(row "$C_RED" "$I_DND" "Do not disturb" "on")"); else rows+=("$(row "$C_MUT" "$I_DND" "Do not disturb" "off")"); fi
  rows+=("$(row "$C_YEL" "$I_HEAD" "Sound output" "choose")")
  bat=$(cat "$TMP/bat" 2>/dev/null)
  MSG="<span foreground='$C_MUT'>${bat:+battery ${bat}%  ·  }←/→ adjust  ·  Enter  ·  Esc</span>"
}

# ---------- main panel ----------
gather_all
sel=2
while true; do
  build
  idx=$(printf '%s\n' "${rows[@]}" | rofi_menu "" "$sel"); rc=$?
  [ "$rc" -eq 1 ] && exit 0
  [ -z "$idx" ] && exit 0
  sel=$idx
  case "$rc" in
    10|11)  # left / right
      [ "$rc" -eq 10 ] && sign="-" || sign="+"
      case "$idx" in
        2) if [ "$sign" = "+" ]; then wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+; else wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-; fi; g_vol ;;
        3) brightnessctl set "5%${sign}" >/dev/null; g_bri ;;
      esac ;;
    0)
      case "$idx" in
        0) wifi_menu; gather_all ;;
        1) bt_menu; gather_all ;;
        2) wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle; g_vol ;;
        4) cur=$(cat "$TMP/prof"); case "$cur" in power-saver) nxt=balanced;; balanced) nxt=performance;; *) nxt=power-saver;; esac
           busctl --system set-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile s "$nxt" 2>/dev/null \
             || powerprofilesctl set "$nxt"
           g_prof ;;
        5) if pgrep -x hyprsunset >/dev/null; then pkill -x hyprsunset; else setsid hyprsunset >/dev/null 2>&1 & sleep 0.2; fi; g_misc ;;
        6) makoctl mode -t dnd >/dev/null 2>&1; g_misc ;;
        7) out_menu ;;
      esac ;;
  esac
done
SCRIPT

cat > "$BIN/music-widget" <<'SCRIPT'
#!/usr/bin/env bash
# music-widget: music player panel with cover art (rofi, on demand: no daemon)
# Keys: Left/Right = seek -10s/+10s | Enter = press button | Esc close
THEME="$HOME/.config/rofi/music.rasi"
CACHE="$HOME/.cache/music-widget"; mkdir -p "$CACHE"
I_WIFI=$'\xef\x87\xab'
I_WOFF=$'\xef\x81\xb1'
I_BT=$'\xef\x8a\x93'
I_VOL=$'\xef\x80\xa8'
I_MUTE=$'\xef\x80\xa6'
I_BRI=$'\xef\x86\x85'
I_PROF=$'\xef\x83\xa4'
I_MOON=$'\xef\x86\x86'
I_DND=$'\xef\x87\xb6'
I_HEAD=$'\xef\x80\xa5'
I_MUSIC=$'\xef\x80\x81'
I_PLAY=$'\xef\x81\x8b'
I_PAUSE=$'\xef\x81\x8c'
I_NEXT=$'\xef\x81\x91'
I_PREV=$'\xef\x81\x88'
I_SHUF=$'\xef\x81\xb4'
I_LOOP=$'\xef\x80\x9e'
I_BAT=$'\xef\x89\x80'

esc() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
fmt() { local s=${1%.*}; printf '%d:%02d' $((s/60)) $((s%60)); }

cover_for() {   # artUrl -> local file path (or empty)
  local url="$1" f
  [ -z "$url" ] && return
  case "$url" in
    file://*) f="${url#file://}"; [ -f "$f" ] && printf '%s' "$f" ;;
    http*)    f="$CACHE/$(printf '%s' "$url" | md5sum | cut -c1-16).img"
              if [ ! -s "$f" ]; then ( curl -sL -m 6 -o "$f.part" "$url" && mv "$f.part" "$f" ) >/dev/null 2>&1 & fi
              [ -s "$f" ] && printf '%s' "$f" ;;
  esac
}

sel=1
while true; do
  if ! playerctl status >/dev/null 2>&1; then
    notify-send -a music -i multimedia-audio-player "Music" "No player is running"
    exit 0
  fi
  IFS='|' read -r status title artist album art len < <(playerctl metadata --format '{{status}}|{{title}}|{{artist}}|{{album}}|{{mpris:artUrl}}|{{mpris:length}}' 2>/dev/null)
  pos=$(playerctl position 2>/dev/null || echo 0)
  lenS=$(( ${len:-0} / 1000000 )); posS=${pos%.*}
  # progress line
  n=26; f=0; [ "$lenS" -gt 0 ] && f=$(( posS * n / lenS )); (( f>n )) && f=$n
  line=""; for ((i=0;i<n;i++)); do if (( i<f )); then line+="━"; elif (( i==f )); then line+="●"; else line+="─"; fi; done
  [ "$status" = "Playing" ] && playico="$I_PAUSE" || playico="$I_PLAY"
  shuf=$(playerctl shuffle 2>/dev/null); loopm=$(playerctl loop 2>/dev/null)

  MSG="<span size='large' weight='bold'>$(printf '%s' "${title:-Unknown}" | cut -c1-44 | esc)</span>
<span foreground='#bb9af7'>$(printf '%s' "${artist:-Unknown artist}" | esc)</span>
<span foreground='#7aa2f7'>$line</span>
<span foreground='#565f89'>$(fmt "$posS")  ·  $(fmt "$lenS")</span>"

  cover=$(cover_for "$art")
  CSTR=""; [ -n "$cover" ] && CSTR="textbox-cover { background-image: url(\"$cover\", both); }"
  [ "$shuf" = "On" ] && sc="#7aa2f7" || sc="#565f89"
  [ "$loopm" = "None" ] && lc="#565f89" || lc="#7aa2f7"
  rows=("<span size='large'>$I_PREV</span>" "<span size='x-large' foreground='#7aa2f7'>$playico</span>" "<span size='large'>$I_NEXT</span>" \
        "<span size='large' foreground='$sc'>$I_SHUF</span>" "<span size='large' foreground='$lc'>$I_LOOP</span>")

  idx=$(printf '%s\n' "${rows[@]}" | rofi -dmenu -no-custom -no-show-icons -markup-rows -format i -p "" -selected-row "$sel" \
        -kb-move-char-back "Control+b" -kb-move-char-forward "Control+f" \
        -kb-custom-1 "Left" -kb-custom-2 "Right" \
        -mesg "$MSG" -theme "$THEME" -theme-str "$CSTR"); rc=$?
  [ "$rc" -eq 1 ] && exit 0
  [ -z "$idx" ] && exit 0
  case "$rc" in
    10) playerctl position 10- >/dev/null 2>&1 ;;
    11) playerctl position 10+ >/dev/null 2>&1 ;;
    0)  sel=$idx
        case "$idx" in
          0) playerctl previous ;;
          1) playerctl play-pause ;;
          2) playerctl next ;;
          3) playerctl shuffle Toggle ;;
          4) case "$loopm" in None) playerctl loop Playlist;; Playlist) playerctl loop Track;; *) playerctl loop None;; esac ;;
        esac
        sleep 0.2 ;;
  esac
done
SCRIPT

cat > "$CFG/rofi/quick.rasi" <<'EOF'
* {
    bg: #1a1b26;
    surface: #24283b;
    fg: #c0caf5;
    muted: #565f89;
    accent: #7aa2f7;
    font: "JetBrainsMono Nerd Font 12";
}
window {
    location: northeast;
    anchor: northeast;
    x-offset: -14px;
    y-offset: 56px;
    width: 450px;
    background-color: @bg;
    border: 2px;
    border-color: @accent;
    border-radius: 18px;
}
mainbox {
    children: [message, listview];
    padding: 14px;
    spacing: 10px;
    background-color: transparent;
}
message {
    padding: 4px 8px;
    background-color: transparent;
    border: 0;
}
textbox {
    text-color: @muted;
    background-color: transparent;
    markup: true;
}
listview {
    lines: 9;
    columns: 1;
    fixed-height: false;
    scrollbar: false;
    spacing: 6px;
    background-color: transparent;
}
element {
    padding: 12px 14px;
    border: 1px;
    border-color: transparent;
    border-radius: 12px;
    background-color: @surface;
    text-color: @fg;
}
element normal.normal, element normal.urgent, element normal.active,
element alternate.normal, element alternate.urgent, element alternate.active {
    background-color: @surface;
    text-color: @fg;
}
element selected.normal, element selected.urgent, element selected.active {
    background-color: #7aa2f733;
    border-color: @accent;
    text-color: @fg;
}
element-text { background-color: transparent; text-color: inherit; markup: true; }
EOF

cat > "$CFG/rofi/music.rasi" <<'EOF'
* {
    bg: #1a1b26;
    surface: #24283b;
    fg: #c0caf5;
    muted: #565f89;
    accent: #7aa2f7;
    font: "JetBrainsMono Nerd Font 12";
}
window {
    location: northeast;
    anchor: northeast;
    x-offset: -14px;
    y-offset: 56px;
    width: 400px;
    background-color: @bg;
    border: 2px;
    border-color: @accent;
    border-radius: 18px;
}
mainbox {
    children: [textbox-cover, message, listview];
    padding: 16px;
    spacing: 12px;
    background-color: transparent;
}
textbox-cover {
    expand: false;
    str: " ";
    padding: 120px 0px;
    border-radius: 14px;
    background-color: @surface;
}
message {
    padding: 4px 6px;
    background-color: transparent;
    border: 0;
}
textbox {
    text-color: @fg;
    background-color: transparent;
    markup: true;
}
listview {
    lines: 1;
    columns: 5;
    fixed-columns: true;
    scrollbar: false;
    spacing: 8px;
    background-color: transparent;
}
element {
    padding: 12px 0px;
    border: 1px;
    border-color: transparent;
    border-radius: 12px;
    background-color: @surface;
    text-color: @fg;
    horizontal-align: 0.5;
}
element normal.normal, element normal.urgent, element normal.active,
element alternate.normal, element alternate.urgent, element alternate.active {
    background-color: @surface;
    text-color: @fg;
}
element selected.normal, element selected.urgent, element selected.active {
    background-color: #7aa2f733;
    border-color: @accent;
    text-color: @fg;
}
element-text { background-color: transparent; text-color: inherit; markup: true; horizontal-align: 0.5; }
EOF

# ---- eww: quick settings / calendar / power menu (windows exist only while open) ----
mkdir -p "$CFG/eww"
cat > "$CFG/eww/eww.yuck" <<'EOF'
;; Tokyo Night: quick settings (notification center), calendar and power menu (eww)
;; Windows exist only while open; data is polled ONLY while a panel is open.

(defvar qs_open false)
(defvar pm_open false)
(defvar cal_open false)
(defvar pm_label "Lock")

(defpoll qs      :interval "2s"  :run-while qs_open  :initial "{}"  `~/.local/bin/qs-state`)
(defpoll media  :interval "3s" :run-while qs_open :initial "{}" `~/.local/bin/qs-media`)
(defpoll cal_time :interval "1s"  :run-while cal_open :initial "--:--:--" `date +%H:%M:%S`)
(defpoll cal_date :interval "30s" :run-while cal_open :initial "" `date '+%d.%m.%Y, %A'`)
(defpoll uptime  :interval "30s" :run-while pm_open  :initial "" `~/.local/bin/qs-uptime`)

;; ---------- widgets ----------
;; ---------- control center ----------
(defwidget sq [icon on action rclick]
  (button :class {on ? "sq on" : "sq"} :onclick action :onrightclick rclick icon))

(defwidget vrow [icon value onchange onopen]
  (box :class "vrow" :orientation "h" :space-evenly false :spacing 12
    (label :class "vrow-i" :text icon)
    (scale :class "slider" :hexpand true :min 0 :max 100 :value value :onchange onchange)
    (button :class "chev" :visible {onopen != ""} :onclick onopen "›")))

(defwidget media-card []
  (box :class "media" :visible {media.playing == true} :orientation "h" :space-evenly false :spacing 14
    (image :class "cover" :visible {media.cover != ""} :path {media.cover} :image-width 64 :image-height 64)
    (box :orientation "v" :space-evenly false :hexpand true :valign "center" :spacing 2
      (label :class "m-title" :halign "start" :limit-width 28 :text {media.title})
      (label :class "m-sub" :halign "start" :limit-width 28 :text {media.artist})
      (box :orientation "h" :space-evenly false :spacing 6 :halign "start"
        (button :class "m-btn" :onclick "playerctl previous" "")
        (button :class "m-btn play" :onclick "playerctl play-pause" {media.status == "Playing" ? "" : ""})
        (button :class "m-btn" :onclick "playerctl next" "")
        (button :class "m-btn" :onclick "~/.local/bin/eww-close; ~/.local/bin/music-widget" "")))))

(defwidget dnd-row []
  (box :class "dnd" :orientation "h" :space-evenly false
    (label :hexpand true :halign "start" :text "Do Not Disturb")
    (button :class {qs.dnd ? "switch on" : "switch"} :onclick "~/.local/bin/qs-act dnd"
      (box :class "track" :orientation "h" :space-evenly false
        (box :class "knob" :halign {qs.dnd ? "end" : "start"} :hexpand true)))))

(defwidget quick []
  (box :class "panel" :orientation "v" :space-evenly false :spacing 14
    (box :orientation "h" :spacing 10
      (sq :icon "" :on {qs.wifi} :action "~/.local/bin/qs-act wifi" :rclick "~/.local/bin/quick-settings wifi")
      (sq :icon "" :on {qs.bt} :action "~/.local/bin/qs-act bt" :rclick "~/.local/bin/quick-settings bt")
      (sq :icon "" :on {qs.night} :action "~/.local/bin/qs-act night" :rclick "")
      (sq :icon "" :on {qs.awake} :action "~/.local/bin/qs-act awake" :rclick "")
      (sq :icon "" :on false :action "~/.local/bin/eww-close; ~/.local/bin/screenshot" :rclick ""))
    (vrow :icon "" :value {qs.vol} :onchange "~/.local/bin/qs-set vol {}" :onopen "~/.local/bin/quick-settings out")
    (vrow :icon "" :value {qs.bri} :onchange "~/.local/bin/qs-set bri {}" :onopen "")
    (media-card)
    (dnd-row)))

(defwidget cal []
  (box :class "cal-wrap" :orientation "v" :space-evenly false :spacing 4
    (label :class "cal-time" :text cal_time)
    (label :class "cal-date" :text cal_date)
    (box :class "cal-sep")
    (calendar :class "cal")))

(defwidget pbtn [icon name]
  (eventbox :onhover "eww update pm_label=${name}"
    (button :class {pm_label == name ? "pbtn sel" : "pbtn"} :onclick "~/.local/bin/pm-action ${name}" icon)))

(defwidget power []
  (box :class "pm" :orientation "v" :space-evenly false :spacing 18
    (label :class "pm-up" :text uptime)
    (box :orientation "h" :space-evenly false :halign "center" :spacing 18
      (pbtn :icon "" :name "Sleep")
      (pbtn :icon "" :name "Logout")
      (pbtn :icon "" :name "Lock")
      (pbtn :icon "" :name "Restart")
      (pbtn :icon "" :name "Shutdown"))
    (label :class "pm-label" :text pm_label)))

;; ---------- windows ----------
(defwindow closer
  :monitor 0
  :namespace "eww-closer"
  :stacking "overlay"
  :exclusive false
  :geometry (geometry :x "0px" :y "0px" :width "100%" :height "100%" :anchor "top left")
  (eventbox :onclick "~/.local/bin/eww-close"
    (box)))

(defwindow quick
  :monitor 0
  :namespace "eww-quick"
  :stacking "overlay"
  :exclusive false
  :geometry (geometry :x "14px" :y "58px" :width "440px" :anchor "top right")
  (quick))

(defwindow calendar
  :monitor 0
  :namespace "eww-calendar"
  :stacking "overlay"
  :exclusive false
  :geometry (geometry :x "0px" :y "58px" :width "360px" :anchor "top center")
  (cal))

(defwindow power
  :monitor 0
  :namespace "eww-power"
  :stacking "overlay"
  :exclusive false
  :geometry (geometry :x "0px" :y "0px" :width "470px" :anchor "center")
  (power))
EOF

cat > "$CFG/eww/eww.scss" <<'EOF'
* {
  all: unset;
  font-family: "JetBrainsMono Nerd Font";
  font-size: 14px;
  color: #c0caf5;
}

/* ---------- Quick settings / notification center ---------- */
.panel {
  background: rgba(14, 14, 20, 0.98);
  border: 1px solid #292e42;
  border-radius: 30px;
  padding: 22px;
}
.p-time    { font-size: 26px; font-weight: bold; }
.p-bat     { color: #c0caf5; font-size: 13px; }

.tile {
  background: #24283b;
  border-radius: 26px;
  padding: 14px 6px 12px 6px;
}
.tile:hover { background: #2b3049; }
.tile-icon {
  background: #1a1b26;
  color: #c0caf5;
  border-radius: 99px;
  min-width: 52px;
  min-height: 52px;
  font-size: 20px;
}
.tile.on .tile-icon { background: #7aa2f7; color: #1a1b26; }
.tile-title { font-weight: bold; font-size: 14px; }
.tile-sub   { color: #565f89; font-size: 12px; }

.card {
  background: #16161e;
  border: 1px solid #292e42;
  border-radius: 26px;
  padding: 14px 16px;
}
.card-title { font-weight: bold; }
.chev { color: #565f89; font-size: 20px; padding: 0 6px; }
.chev:hover { color: #c0caf5; }

scale trough {
  background: #24283b;
  border-radius: 99px;
  min-height: 40px;
  min-width: 300px;
}
scale trough highlight {
  background: #7aa2f7;
  border-radius: 99px;
}
scale trough slider { min-width: 0; min-height: 0; background: transparent; }
.slider-icon { color: #1a1b26; padding-left: 16px; font-size: 16px; }

.media .m-title  { font-weight: bold; }
.media .m-artist { color: #bb9af7; font-size: 13px; }
.m-btn {
  background: #24283b;
  border-radius: 99px;
  min-width: 36px;
  min-height: 36px;
  padding: 0 4px;
}
.m-btn:hover { background: #2b3049; }
.m-btn.play { background: #7aa2f7; color: #1a1b26; }

.sec-title { font-weight: bold; font-size: 16px; }
.clear-btn {
  background: #24283b;
  color: #7aa2f7;
  border-radius: 99px;
  padding: 4px 14px;
  font-size: 13px;
}
.clear-btn:hover { background: #2b3049; }
.empty { padding: 24px 16px; }
.bell { font-size: 26px; color: #565f89; }
.caught { color: #565f89; font-size: 13px; }
.ncard { background: #24283b; border-radius: 20px; padding: 12px 16px; }
.notif-app  { color: #565f89; font-size: 12px; }
.notif-sum  { font-weight: bold; }
.notif-body { color: #c0caf5; font-size: 13px; }

/* ---------- Calendar ---------- */
.cal-wrap {
  background: rgba(14, 14, 20, 0.98);
  border: 1px solid #292e42;
  border-radius: 30px;
  padding: 22px 24px 18px 24px;
}
.cal-time {
  font-size: 50px;
  font-weight: bold;
  color: #7aa2f7;
  text-shadow: 0 0 16px rgba(122, 162, 247, 0.45);
}
.cal-date { color: #c0caf5; font-size: 15px; margin-bottom: 6px; }
.cal-sep { min-height: 1px; background: #292e42; margin: 10px 0 8px 0; }
calendar {
  color: #c0caf5;
  font-size: 14px;
  padding: 4px;
}
calendar.header { font-weight: bold; font-size: 15px; padding-bottom: 10px; color: #7aa2f7; }
calendar.button {
  background: #24283b;
  border-radius: 99px;
  padding: 4px 10px;
  color: #c0caf5;
}
calendar.button:hover { background: #2b3049; }
calendar.highlight { color: #bb9af7; font-size: 13px; font-weight: bold; }
calendar:selected { background: #7aa2f7; color: #1a1b26; border-radius: 99px; }
calendar:indeterminate { color: #414868; }

/* ---------- Power menu ---------- */
.pm {
  background: rgba(14, 14, 20, 0.98);
  border: 1px solid #292e42;
  border-radius: 34px;
  padding: 24px 34px;
}
.pm-up { color: #565f89; font-size: 13px; }
.pbtn {
  background: #24283b;
  color: #c0caf5;
  border-radius: 99px;
  min-width: 62px;
  min-height: 62px;
  font-size: 22px;
}
.pbtn.sel { background: #7aa2f7; color: #1a1b26; }
.pm-label { font-weight: bold; font-size: 15px; }

/* ---------- control center (phone / KDE style) ---------- */
.sq {
  background: #24283b;
  color: #c0caf5;
  border-radius: 20px;
  min-width: 62px;
  min-height: 62px;
  font-size: 20px;
}
.sq:hover { background: #2b3049; }
.sq.on { background: #7aa2f7; color: #1a1b26; }
.pw {
  background: #24283b;
  border-radius: 99px;
  padding: 11px 6px;
  font-weight: bold;
}
.pw:hover { background: #2b3049; }
.vrow { padding: 2px 2px; }
.vrow-i { font-size: 18px; color: #c0caf5; min-width: 26px; }
.chev {
  background: #24283b;
  border-radius: 14px;
  min-width: 42px;
  min-height: 42px;
  font-size: 22px;
  color: #c0caf5;
}
.chev:hover { background: #2b3049; }
.media {
  background: #1a1b26;
  border: 1px solid #292e42;
  border-radius: 24px;
  padding: 14px 16px;
}
.cover { border-radius: 16px; }
.m-title { font-weight: bold; font-size: 15px; }
.m-sub { color: #bb9af7; font-size: 13px; }
.m-btn { background: transparent; color: #c0caf5; font-size: 15px; padding: 5px 10px; border-radius: 99px; }
.m-btn:hover { background: #24283b; }
.m-btn.play { background: #7aa2f7; color: #1a1b26; }
.sec-title { font-weight: bold; font-size: 15px; }
.clear { background: #24283b; border-radius: 99px; padding: 6px 16px; font-size: 13px; }
.clear:hover { background: #2b3049; }
.ncard { background: #24283b; border-radius: 18px; padding: 12px 16px; }
.n-app { color: #565f89; font-size: 12px; }
.n-sum { font-weight: bold; }
.n-body { color: #c0caf5; font-size: 13px; }
.empty { color: #565f89; padding: 14px 0; }
.dnd { background: #24283b; border-radius: 99px; padding: 10px 18px 10px 22px; }
.switch .track { background: #1a1b26; border-radius: 99px; min-width: 52px; min-height: 28px; padding: 3px; }
.switch .knob { background: #565f89; border-radius: 99px; min-width: 22px; min-height: 22px; }
.switch.on .track { background: #7aa2f7; }
.switch.on .knob { background: #1a1b26; }

/* icon colours inside buttons (the label node has its own colour) */
.sq label { color: #c0caf5; }
.sq.on label { color: #1a1b26; }
.m-btn label { color: #c0caf5; }
.m-btn.play label { color: #1a1b26; }
.pbtn label { color: #c0caf5; }
.pbtn.sel label { color: #1a1b26; }
EOF

cat > "$BIN/qs-set" <<'SCRIPT'
#!/usr/bin/env bash
# qs-set vol|bri <value>   (value may be a float from the slider)
v=$(printf '%.0f' "${2:-0}")
case "$1" in
  vol) wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ "${v}%" ;;
  bri) [ "$v" -lt 1 ] && v=1; brightnessctl set "${v}%" >/dev/null ;;
esac
SCRIPT

cat > "$BIN/rice-check" <<'SCRIPT'
#!/usr/bin/env bash
# rice-check: shows what is slow / heavy / broken. Paste the whole output when you ask for help.
echo "===== rice-check ====="
echo "version: $(cat ~/.config/hypr-tokyo.version 2>/dev/null || echo 'unknown -> you are running an OLD install')   theme: $(cat ~/.config/themes/.current 2>/dev/null)"
echo; echo "-- Hyprland config errors (empty = good)"; hyprctl configerrors 2>&1 | head -5
echo; echo "-- monitor / scale"; hyprctl monitors 2>/dev/null | grep -E "^Monitor|scale"
echo; echo "-- RAM of the desktop processes"
ps -eo rss=,comm= | awk '$2 ~ /^(Hyprland|waybar|mako|eww|awww-daemon|swww-daemon|hypridle|hyprsunset|wl-paste|hyprpolkitagent|polkit-kde-aut|kitty|rofi)$/ {a[$2]+=$1} END {for (k in a) printf "%8.1f MB  %s\n", a[k]/1024, k}' | sort -rn
echo; echo "-- stalls (PSI: the avg10 numbers should be close to 0)"
for r in cpu io memory; do printf '%-7s %s\n' "$r" "$(head -1 /proc/pressure/$r 2>/dev/null)"; done
echo "load: $(cut -d' ' -f1-3 /proc/loadavg)   power profile: $(powerprofilesctl get 2>/dev/null)   governor: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
echo; echo "-- top CPU right now"; ps -eo pcpu=,rss=,comm= --sort=-pcpu | head -6 | awk '{printf "%5s%%  %7.0f MB  %s\n",$1,$2/1024,$3}'
echo; echo "-- speed (each should be under 0.15 s)"
bench() { local t0 t1; t0=$(date +%s.%N); "$@" >/dev/null 2>&1; t1=$(date +%s.%N); awk -v a="$t0" -v b="$t1" -v n="$*" 'BEGIN{printf "%6.2f s   %s\n", b-a, n}'; }
bench hyprctl version; bench eww ping; bench "$HOME/.local/bin/qs-state"; bench rofi -dump-config; bench kitty --version
echo; echo "-- launcher: desktop entries"
echo "entries: $(ls /usr/share/applications "$HOME/.local/share/applications" 2>/dev/null | grep -c '\.desktop$')"
echo; echo "-- portals / failed services"
systemctl --user is-active xdg-desktop-portal xdg-desktop-portal-hyprland 2>&1 | tr '\n' ' '; echo
systemctl --failed --no-legend 2>/dev/null | head -5; systemctl --user --failed --no-legend 2>/dev/null | head -5
echo; echo "-- boot"; systemd-analyze 2>/dev/null | head -1; systemd-analyze blame 2>/dev/null | head -5
echo; echo "-- cursor / blur"; ls /usr/share/icons 2>/dev/null | grep -i bibata | head -2; hyprctl getoption decoration:blur:enabled 2>/dev/null | head -2
echo
echo "== click latency log (last 8 panel opens)"
tail -8 "$HOME/.cache/rice-latency.log" 2>/dev/null || echo "(nothing logged yet: click the control center once)"
echo "launcher icons: $(grep -h LAUNCHER_ICONS "$HOME/.config/rice.conf" 2>/dev/null | tail -1)"
SCRIPT

cat > "$BIN/qs-uptime" <<'SCRIPT'
#!/usr/bin/env bash
awk '{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60);
      if (d>0) printf "Up %d d %d h %d min", d, h, m; else printf "Up %d h %d min", h, m}' /proc/uptime
SCRIPT

cat > "$BIN/eww-close" <<'SCRIPT'
#!/usr/bin/env bash
timeout 1 eww close closer quick calendar power >/dev/null 2>&1
timeout 1 eww update qs_open=false pm_open=false cal_open=false >/dev/null 2>&1
exit 0
SCRIPT

cat > "$BIN/qs-state" <<'SCRIPT'
#!/usr/bin/env bash
# qs-state            -> prints the cached state INSTANTLY, refreshes the cache in the background
# qs-state --refresh  -> recompute now (parallel, with timeouts) and update the cache
CACHE="${XDG_RUNTIME_DIR:-/tmp}/qs-state.json"

compute() {
  local d; d=$(mktemp -d)
  { wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null > "$d/vol"; } &
  { brightnessctl -m 2>/dev/null | cut -d, -f4 | tr -d '%' > "$d/bri"; } &
  { timeout 2 nmcli -t -f TYPE,STATE,CONNECTION dev status 2>/dev/null \
      | awk -F: '$1=="wifi"{print $2"\t"$3; exit}' > "$d/net"; } &
  { if timeout 2 bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then
      printf 'on\t%s\n' "$(timeout 2 bluetoothctl devices Connected 2>/dev/null | head -1 | cut -d' ' -f3-)"
    else printf 'off\t\n'; fi > "$d/bt"; } &
  { if pgrep -x hyprsunset >/dev/null; then echo true; else echo false; fi > "$d/night"; } &
  { if pgrep -x hypridle >/dev/null; then echo false; else echo true; fi > "$d/awake"; } &
  { if makoctl mode 2>/dev/null | grep -qx dnd; then echo true; else echo false; fi > "$d/dnd"; } &
  wait

  local vline vol muted bri ns nc wifi ssid bs bd bt night awake dnd
  vline=$(cat "$d/vol" 2>/dev/null)
  vol=$(awk '{printf "%d",$2*100}' <<<"$vline"); vol=${vol:-0}
  muted=false; grep -q MUTED <<<"$vline" && muted=true
  bri=$(cat "$d/bri" 2>/dev/null); bri=${bri:-0}
  wifi=false; ssid=""
  IFS=$'\t' read -r ns nc < "$d/net" 2>/dev/null
  if [ -n "$ns" ] && [ "$ns" != "unavailable" ]; then wifi=true; ssid=${nc:-Not connected}; fi
  IFS=$'\t' read -r bs bd < "$d/bt" 2>/dev/null
  bt=false; [ "$bs" = "on" ] && bt=true
  night=$(cat "$d/night"); awake=$(cat "$d/awake"); dnd=$(cat "$d/dnd")
  jq -nc --argjson vol "$vol" --argjson muted "$muted" --argjson bri "$bri" \
    --argjson wifi "$wifi" --arg ssid "$ssid" --argjson bt "$bt" --arg btdev "$bd" \
    --argjson night "$night" --argjson awake "$awake" --argjson dnd "$dnd" \
    '{vol:$vol,muted:$muted,bri:$bri,wifi:$wifi,ssid:$ssid,bt:$bt,btdev:$btdev,night:$night,awake:$awake,dnd:$dnd}' \
    > "$CACHE.tmp" && mv "$CACHE.tmp" "$CACHE"
  rm -rf "$d"
}

if [ "${1:-}" = "--refresh" ]; then compute; exit 0; fi
if [ -s "$CACHE" ]; then cat "$CACHE"; else compute; cat "$CACHE" 2>/dev/null || echo '{}'; fi
( flock -n 9 || exit 0; compute ) 9>"$CACHE.lock" >/dev/null 2>&1 &
SCRIPT

cat > "$BIN/qs-act" <<'SCRIPT'
#!/usr/bin/env bash
# qs-act wifi|bt|night|awake|dnd|clear|mute|none
case "$1" in
  wifi)  if [ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ]; then nmcli radio wifi off; else nmcli radio wifi on; fi ;;
  bt)    if bluetoothctl show 2>/dev/null | grep -q 'Powered: yes'; then bluetoothctl power off >/dev/null; else bluetoothctl power on >/dev/null; fi ;;
  night) if pgrep -x hyprsunset >/dev/null; then pkill -x hyprsunset; else setsid hyprsunset >/dev/null 2>&1 & fi ;;
  awake) if pgrep -x hypridle >/dev/null; then pkill -x hypridle; else setsid hypridle >/dev/null 2>&1 & fi ;;   # screen never locks/sleeps while "awake" is on
  dnd)   makoctl mode -t dnd >/dev/null 2>&1 ;;
  clear) pkill -x mako; sleep 0.1; setsid mako >/dev/null 2>&1 & ;;   # a restart empties the history too
  mute)  wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ;;
esac
"$HOME/.local/bin/qs-state" --refresh
eww poll qs >/dev/null 2>&1 || true
eww poll notifs >/dev/null 2>&1 || true
SCRIPT

cat > "$BIN/qs-media" <<'SCRIPT'
#!/usr/bin/env bash
# prints the cached player state instantly (playerctl can be slow); refreshes it in the background
CACHE="${XDG_RUNTIME_DIR:-/tmp}/qs-media.json"; ART="$HOME/.cache/music-widget"; mkdir -p "$ART"
refresh() {
  if ! timeout 1 playerctl status >/dev/null 2>&1; then echo '{"playing":false}' > "$CACHE.tmp"; mv "$CACHE.tmp" "$CACHE"; return; fi
  local st t a u f cover=""
  st=$(timeout 1 playerctl status 2>/dev/null); t=$(timeout 1 playerctl metadata title 2>/dev/null)
  a=$(timeout 1 playerctl metadata artist 2>/dev/null); u=$(timeout 1 playerctl metadata mpris:artUrl 2>/dev/null)
  case "$u" in
    file://*) f="${u#file://}"; [ -f "$f" ] && cover="$f" ;;
    http*)    f="$ART/$(printf '%s' "$u" | md5sum | cut -c1-16).img"
              if [ -s "$f" ]; then cover="$f"; else ( curl -sL -m 6 -o "$f.part" "$u" && mv "$f.part" "$f" ) >/dev/null 2>&1 & fi ;;
  esac
  jq -nc --arg s "$st" --arg t "$t" --arg a "$a" --arg c "$cover" '{playing:true,status:$s,title:$t,artist:$a,cover:$c}' > "$CACHE.tmp" && mv "$CACHE.tmp" "$CACHE"
}
if [ -s "$CACHE" ]; then cat "$CACHE"; else echo '{"playing":false}'; fi
( flock -n 9 || exit 0; refresh ) 9>"$CACHE.lock" >/dev/null 2>&1 &
SCRIPT

cat > "$BIN/eww-toggle" <<'SCRIPT'
#!/usr/bin/env bash
# eww-toggle quick|calendar|power : open the panel (click outside closes it); the same call again closes it.
# Never waits long: if eww does not answer, the click still does something instantly (rofi fallback).
w="$1"
LOG="$HOME/.cache/rice-latency.log"; mkdir -p "$HOME/.cache"
t0=$(date +%s%N)
note() { echo "$(date +%T) eww-toggle $w: $1" >> "$LOG"; }
fallback() {
  note "eww not answering -> fallback"
  exec 9>&-                                    # release the lock before exec
  case "$w" in
    quick)    exec "$HOME/.local/bin/quick-settings" ;;
    power)    exec "$HOME/.local/bin/system-menu" ;;
    calendar) exec "$HOME/.local/bin/bar-popup" clock ;;
  esac
  exit 0
}
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/eww-toggle.lock"; flock -w 1 9 || exit 0

if ! timeout 0.6 eww ping >/dev/null 2>&1; then
  pgrep -x eww >/dev/null && pkill -9 -x eww && sleep 0.1      # a hung daemon: replace it
  setsid eww daemon 9>&- >/dev/null 2>&1 &     # 9>&- : the daemon must not keep the lock
  ok=0
  for _ in $(seq 1 10); do
    if timeout 0.3 eww ping >/dev/null 2>&1; then ok=1; break; fi
    sleep 0.1
  done
  [ "$ok" = 1 ] || fallback
fi

active=$(timeout 1 eww active-windows 2>/dev/null)
if grep -q "^$w:" <<<"$active"; then exec "$HOME/.local/bin/eww-close"; fi
for o in quick calendar power; do
  if [ "$o" != "$w" ] && grep -q "^$o:" <<<"$active"; then timeout 1 eww close "$o" >/dev/null 2>&1; fi
done
case "$w" in
  quick)    timeout 1 eww update qs_open=true  cal_open=false pm_open=false ;;
  calendar) timeout 1 eww update qs_open=false cal_open=true  pm_open=false ;;
  power)    timeout 1 eww update qs_open=false cal_open=false pm_open=true pm_label=Lock ;;
esac
if grep -q "^closer:" <<<"$active"; then timeout 2 eww open "$w"; else timeout 2 eww open-many closer "$w"; fi
note "$(( ($(date +%s%N) - t0) / 1000000 )) ms"
SCRIPT

cat > "$BIN/pm-action" <<'SCRIPT'
#!/usr/bin/env bash
# pm-action Sleep|Logout|Lock|Restart|Shutdown
"$HOME/.local/bin/eww-close"
case "$1" in
  Lock)     sleep 0.15; hyprlock ;;
  Sleep)    systemctl suspend ;;
  Logout)   loginctl terminate-user "$USER" ;;
  Restart)  systemctl reboot --no-wall ;;
  Shutdown) systemctl poweroff --no-wall ;;
esac
SCRIPT

chmod +x "$BIN"/qs-state "$BIN"/qs-media "$BIN"/qs-set "$BIN"/qs-act "$BIN"/rice-check "$BIN"/qs-uptime "$BIN"/eww-close "$BIN"/eww-toggle "$BIN"/pm-action

cat > "$BIN/btop-float" <<'SCRIPT'
#!/usr/bin/env bash
# click CPU / RAM / temperature in the bar: btop in a floating window; click again closes it
if pgrep -f 'class btop-float' >/dev/null; then pkill -f 'class btop-float'; exit 0; fi
exec kitty --class btop-float --title btop -e btop
SCRIPT

cat > "$BIN/launcher" <<'SCRIPT'
#!/usr/bin/env bash
# tap the Arch logo (or Super): open the launcher; again: close it
# Icons are ON. To turn them off (a bit faster):  echo LAUNCHER_ICONS=0 > ~/.config/rice.conf
pkill -x rofi && exit 0
[ -f "$HOME/.config/rice.conf" ] && . "$HOME/.config/rice.conf"
args=()
[ "${LAUNCHER_ICONS:-1}" = 1 ] || args+=(-no-show-icons)
exec rofi -show drun "${args[@]}"
SCRIPT
printf '# LAUNCHER_ICONS=1 shows app icons in the launcher, 0 hides them (a bit faster)\nLAUNCHER_ICONS=1\n' > "$CFG/rice.conf"
chmod +x "$BIN"/launcher "$BIN"/btop-float
chmod +x "$BIN"/wallpaper-slideshow "$BIN"/clipboard-menu "$BIN"/bar-popup "$BIN"/screenshot "$BIN"/quick-settings "$BIN"/music-widget

# old fuzzel-based menu from earlier setups (fuzzel is gone): replaced by system-menu
rm -f "$BIN/power-menu"

# ------------------------------------------------------------
# 7) kitty
# ------------------------------------------------------------
cat > "$CFG/kitty/kitty.conf" <<'EOF'
font_family JetBrainsMono Nerd Font
font_size 11.5
shell fish

# see-through terminal: Hyprland blurs what is behind it
background_opacity 0.85
dynamic_background_opacity yes

# fast and light
linux_display_server wayland
repaint_delay 8
input_delay 1
sync_to_monitor yes
scrollback_lines 4000
update_check_interval 0
allow_remote_control no
enable_audio_bell no
confirm_os_window_close 0
hide_window_decorations yes

window_padding_width 12
cursor_shape block
cursor_blink_interval 0

tab_bar_style powerline
tab_powerline_style angled

map ctrl+c copy_or_interrupt
map ctrl+v paste_from_clipboard

include colors.conf
EOF

cat > "$CFG/kitty/colors.conf" <<EOF
foreground #$FG
background #$BG
selection_foreground #$BG
selection_background #$BLUE
cursor #$FG
cursor_text_color #$BG
url_color #$CYAN
active_border_color #$BLUE
inactive_border_color #$BORDER_INACTIVE
active_tab_background #$BLUE
active_tab_foreground #$BG
inactive_tab_background #$SURFACE
inactive_tab_foreground #$MUTED
tab_bar_background #$BG_DARK
color0  #$BG_DARK
color8  #$MUTED
color1  #$RED
color9  #$RED
color2  #$GREEN
color10 #$GREEN
color3  #$YELLOW
color11 #$YELLOW
color4  #$BLUE
color12 #$BLUE
color5  #$PURPLE
color13 #$PURPLE
color6  #$CYAN
color14 #$CYAN
color7  #$FG
color15 #$FG
EOF

# ------------------------------------------------------------
# 8) fish
# ------------------------------------------------------------
cat > "$CFG/fish/config.fish" <<'EOF'
set -g fish_greeting
if status is-interactive
    starship init fish --print-full-init | source
    zoxide init fish | source

    alias ls 'eza --icons --group-directories-first'
    alias ll 'eza -l --icons --group-directories-first'
    alias cat 'bat --paging=never'
    alias update 'sudo pacman -Syu'
end
EOF

if have fish; then
fish -c "
set -U fish_color_normal $FG
set -U fish_color_command $BLUE
set -U fish_color_keyword $PURPLE
set -U fish_color_quote $GREEN
set -U fish_color_redirection $CYAN
set -U fish_color_end $ORANGE
set -U fish_color_error $RED
set -U fish_color_param $FG
set -U fish_color_comment $MUTED
set -U fish_color_operator $CYAN
set -U fish_color_escape $CYAN
set -U fish_color_autosuggestion $MUTED
set -U fish_color_cancel $RED
set -U fish_color_selection --background=$SURFACE
set -U fish_color_search_match --background=$SURFACE
set -U fish_pager_color_progress $MUTED
set -U fish_pager_color_prefix $CYAN
set -U fish_pager_color_completion $FG
set -U fish_pager_color_description $MUTED
set -U fish_pager_color_selected_background --background=$SURFACE
" 2>/dev/null || true
fi

# ------------------------------------------------------------
# 9) starship
# ------------------------------------------------------------
cat > "$CFG/starship.toml" <<'EOF'
"$schema" = 'https://starship.rs/config-schema.json'
palette = "tokyonight"
add_newline = true

format = """
[\ue0b6](fg:blue)$os$username[\ue0b0](bg:purple fg:blue)$directory[\ue0b0](bg:surface fg:purple)$git_branch$git_status[\ue0b0](fg:surface)
$character"""
right_format = "$cmd_duration$time"

[os]
disabled = false
style = "bg:blue fg:base"
format = "[ $symbol ]($style)"

[os.symbols]
Arch = "\uf303"
Linux = "\uf17c"

[username]
show_always = true
style_user = "bg:blue fg:base"
style_root = "bg:red fg:base"
format = "[$user ]($style)"

[directory]
style = "bg:purple fg:base"
format = "[ $path ]($style)"
truncation_length = 3
truncation_symbol = "…/"

[git_branch]
symbol = "\uf418"
style = "bg:surface fg:cyan"
format = "[ $symbol $branch ]($style)"

[git_status]
style = "bg:surface fg:orange"
format = "[$all_status$ahead_behind ]($style)"

[cmd_duration]
min_time = 2000
format = "[ $duration ](fg:muted)"

[time]
disabled = false
time_format = "%H:%M"
format = "[ $time ](fg:muted)"

[character]
success_symbol = "[❯](bold fg:green)"
error_symbol = "[❯](bold fg:red)"
EOF
cat >> "$CFG/starship.toml" <<EOF

[palettes.tokyonight]
base = "#$BG"
mantle = "#$BG_DARK"
surface = "#$SURFACE"
text = "#$FG"
muted = "#$MUTED"
blue = "#$BLUE"
purple = "#$PURPLE"
cyan = "#$CYAN"
green = "#$GREEN"
red = "#$RED"
orange = "#$ORANGE"
yellow = "#$YELLOW"
EOF

# ------------------------------------------------------------
# 10) fastfetch / btop / cava
# ------------------------------------------------------------
cat > "$CFG/fastfetch/config.jsonc" <<EOF
{
  "\$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",
  "logo": {
    "type": "small",
    "color": { "1": "$(tc "$BLUE")" },
    "padding": { "top": 1, "right": 3 }
  },
  "display": {
    "separator": "  ",
    "color": { "keys": "$(tc "$BLUE")", "title": "$(tc "$PURPLE")" }
  },
  "modules": [
    "title",
    { "type": "os",     "key": "os",  "format": "{name}" },
    { "type": "kernel", "key": "ker", "format": "{release}" },
    { "type": "uptime", "key": "up" },
    { "type": "shell",  "key": "sh",  "format": "{pretty-name}" },
    { "type": "wm",     "key": "wm",  "format": "{pretty-name}" },
    { "type": "memory", "key": "mem", "format": "{used} / {total}" },
    "break",
    { "type": "colors", "symbol": "circle" }
  ]
}
EOF

cat > "$CFG/btop/themes/tokyonight.theme" <<EOF
theme[main_bg]="#$BG"
theme[main_fg]="#$FG"
theme[title]="#$FG"
theme[hi_fg]="#$BLUE"
theme[selected_bg]="#$SURFACE"
theme[selected_fg]="#$BLUE"
theme[inactive_fg]="#$MUTED"
theme[graph_text]="#$FG"
theme[meter_bg]="#$SURFACE"
theme[proc_misc]="#$CYAN"
theme[cpu_box]="#$MUTED"
theme[mem_box]="#$MUTED"
theme[net_box]="#$MUTED"
theme[proc_box]="#$MUTED"
theme[div_line]="#$MUTED"
EOF
for k in cpu temp; do
  { echo "theme[${k}_start]=\"#$GREEN\""; echo "theme[${k}_mid]=\"#$YELLOW\""; echo "theme[${k}_end]=\"#$RED\""; } >> "$CFG/btop/themes/tokyonight.theme"
done
for k in free cached available used download upload; do
  { echo "theme[${k}_start]=\"#$BLUE\""; echo "theme[${k}_mid]=\"#$PURPLE\""; echo "theme[${k}_end]=\"#$CYAN\""; } >> "$CFG/btop/themes/tokyonight.theme"
done
if grep -q '^color_theme' "$CFG/btop/btop.conf" 2>/dev/null; then
  sed -i 's/^color_theme.*/color_theme = "tokyonight"/' "$CFG/btop/btop.conf"
else
  echo 'color_theme = "tokyonight"' >> "$CFG/btop/btop.conf"
fi

cat > "$CFG/cava/config" <<EOF
[general]
framerate = 60
bars = 0

[input]
method = pulse
source = auto

[output]
method = noncurses

[color]
gradient = 1
gradient_color_1 = '#$CYAN'
gradient_color_2 = '#$CYAN'
gradient_color_3 = '#$BLUE'
gradient_color_4 = '#$BLUE'
gradient_color_5 = '#$PURPLE'
gradient_color_6 = '#$PURPLE'
gradient_color_7 = '#$RED'
gradient_color_8 = '#$RED'
EOF

# ------------------------------------------------------------
# 11) Rofi (Omarchy-style) + System menu
# ------------------------------------------------------------
cat > "$CFG/rofi/config.rasi" <<EOF
configuration {
    modi: "drun,themes:$HOME/.local/bin/theme-menu";
    show-icons: true;
    icon-theme: "Papirus-Dark";
    drun-display-format: "{name}";
    display-drun: "  Apps";
    display-themes: "  Themes";
    font: "JetBrainsMono Nerd Font 14";
}

* {
    bg: #0e0e14;
    surface: #24283b;
    line: #292e42;
    fg: #c0caf5;
    muted: #565f89;
    accent: #7aa2f7;
}

/* same look as the power menu: dark, soft border, big rounded corners */
window {
    width: 640px;
    location: center;
    anchor: center;
    background-color: @bg;
    border: 1px;
    border-color: @line;
    border-radius: 30px;
}
mainbox {
    children: [inputbar, mode-switcher, listview];
    padding: 22px;
    spacing: 14px;
    background-color: transparent;
}
inputbar {
    children: [prompt, entry];
    padding: 14px 20px;
    spacing: 14px;
    background-color: @surface;
    border-radius: 99px;
}
prompt { text-color: @accent; background-color: transparent; }
entry {
    text-color: @fg;
    background-color: transparent;
    placeholder: "Search...";
    placeholder-color: @muted;
}
/* the two tabs: Apps | Themes (click, or Shift+Right / Ctrl+Tab) */
mode-switcher {
    spacing: 10px;
    background-color: transparent;
}
button {
    padding: 10px 22px;
    border-radius: 99px;
    background-color: @surface;
    text-color: @muted;
    horizontal-align: 0.5;
}
button selected {
    background-color: @accent;
    text-color: @bg;
}
listview {
    lines: 7;
    columns: 1;
    fixed-height: true;
    scrollbar: false;
    spacing: 4px;
    background-color: transparent;
}
element {
    padding: 12px 16px;
    spacing: 16px;
    border-radius: 18px;
    background-color: transparent;
    text-color: @fg;
}
element normal.normal, element normal.urgent, element normal.active,
element alternate.normal, element alternate.urgent, element alternate.active {
    background-color: transparent;
    text-color: @fg;
}
element selected.normal, element selected.urgent, element selected.active {
    background-color: @accent;
    text-color: @bg;
}
element-text { background-color: transparent; text-color: inherit; }
element-icon { size: 30px; background-color: transparent; }
EOF

cat > "$BIN/system-menu" <<'SCRIPT'
#!/usr/bin/env bash
# Omarchy-style System menu (Lock / Suspend / Logout / Restart / Shutdown)
I_LOCK=$'\xef\x80\xa3'
I_SUSP=$'\xf3\xb0\x92\xb2'
I_OUT=$'\xf3\xb0\x8d\x83'
I_REST=$'\xf3\xb0\x9c\x89'
I_OFF=$'\xf3\xb0\x90\xa5'

choice=$(printf '%s  Lock\n%s  Suspend\n%s  Logout\n%s  Restart\n%s  Shutdown\n' \
  "$I_LOCK" "$I_SUSP" "$I_OUT" "$I_REST" "$I_OFF" \
  | rofi -dmenu -i -p "System" -theme-str 'window { width: 320px; } listview { lines: 5; }')

case "$choice" in
  *Lock*)     loginctl lock-session ;;
  *Suspend*)  systemctl suspend ;;
  *Logout*)   qdbus6 org.kde.Shutdown /Shutdown logout ;;
  *Restart*)  systemctl reboot --no-wall ;;
  *Shutdown*) systemctl poweroff --no-wall ;;
esac
SCRIPT
chmod +x "$BIN/system-menu"

# ------------------------------------------------------------
# 12) VS Code
# ------------------------------------------------------------
VS_DIR="$CFG/Code/User"
mkdir -p "$VS_DIR"
VS_NEW='{
  "workbench.colorTheme": "Tokyo Night",
  "workbench.iconTheme": "material-icon-theme",
  "editor.fontFamily": "JetBrainsMono Nerd Font, monospace",
  "editor.fontSize": 14,
  "editor.fontLigatures": true,
  "editor.minimap.enabled": false,
  "editor.cursorBlinking": "smooth",
  "editor.formatOnSave": true,
  "editor.bracketPairColorization.enabled": true,
  "terminal.integrated.fontFamily": "JetBrainsMono Nerd Font",
  "terminal.integrated.defaultProfile.linux": "fish",
  "window.titleBarStyle": "custom",
  "window.menuBarVisibility": "toggle",
  "workbench.startupEditor": "none",
  "files.autoSave": "afterDelay"
}'
if [ ! -f "$VS_DIR/settings.json" ]; then
  echo "$VS_NEW" | jq . > "$VS_DIR/settings.json" 2>/dev/null || echo "$VS_NEW" > "$VS_DIR/settings.json"
elif have jq && jq empty "$VS_DIR/settings.json" 2>/dev/null; then
  tmp=$(mktemp)
  jq -s '.[0] * .[1]' "$VS_DIR/settings.json" <(echo "$VS_NEW") > "$tmp" && mv "$tmp" "$VS_DIR/settings.json"
else
  echo "$VS_NEW" > "$VS_DIR/settings.tokyonight.json"
  FAILED+=("VS Code settings.json has comments: merge $VS_DIR/settings.tokyonight.json by hand")
fi
printf -- "--ozone-platform-hint=auto\n" > "$CFG/code-flags.conf"
if have code; then
  for e in enkia.tokyo-night Catppuccin.catppuccin-vsc jdinhlife.gruvbox PKief.material-icon-theme; do
    code --install-extension "$e" >/dev/null 2>&1 || FAILED+=("VS Code extension $e")
  done
fi

# ------------------------------------------------------------
# 13) Nautilus as the file manager (no GNOME desktop) + Tokyo Night GTK
# ------------------------------------------------------------
cat > "$CFG/gtk-4.0/gtk.css" <<EOF
@define-color accent_color #$BLUE;
@define-color accent_bg_color #$BLUE;
@define-color accent_fg_color #$BG;
@define-color window_bg_color #$BG;
@define-color window_fg_color #$FG;
@define-color view_bg_color #$BG_DARK;
@define-color view_fg_color #$FG;
@define-color headerbar_bg_color #$BG_DARK;
@define-color headerbar_fg_color #$FG;
@define-color headerbar_border_color #$BORDER_INACTIVE;
@define-color sidebar_bg_color #$BG_DARK;
@define-color sidebar_fg_color #$FG;
@define-color card_bg_color #$SURFACE;
@define-color card_fg_color #$FG;
@define-color popover_bg_color #$SURFACE;
@define-color popover_fg_color #$FG;
@define-color dialog_bg_color #$SURFACE;
@define-color dialog_fg_color #$FG;
@define-color destructive_bg_color #$RED;
@define-color error_bg_color #$RED;
@define-color success_bg_color #$GREEN;
@define-color warning_bg_color #$YELLOW;
EOF
cp "$CFG/gtk-4.0/gtk.css" "$CFG/gtk-3.0/gtk.css"

cat > "$CFG/gtk-3.0/settings.ini" <<'EOF'
[Settings]
gtk-theme-name=adw-gtk3-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Ice
gtk-font-name=JetBrainsMono Nerd Font 10
gtk-application-prefer-dark-theme=1
EOF
cp "$CFG/gtk-3.0/settings.ini" "$CFG/gtk-4.0/settings.ini"

have gsettings && {
  gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null
  gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' 2>/dev/null
  gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null
  gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Ice' 2>/dev/null
}
true

if have xdg-mime; then
  xdg-mime default thunar.desktop inode/directory
fi
have xdg-settings && xdg-settings set default-web-browser firefox.desktop 2>/dev/null
true

# ------------------------------------------------------------
# 13b) Wallpaper: ~/Downloads/hamza.(jpg|jpeg|png|webp) -> ~/Pictures/Wallpapers
#      (new PC: put the file in ~/Downloads, then run this script)
# ------------------------------------------------------------
WALL_NAME="hamza"
wall_src=$(find "$HOME/Downloads" -maxdepth 1 -type f \( -iname "$WALL_NAME.jpg" -o -iname "$WALL_NAME.jpeg" -o -iname "$WALL_NAME.png" -o -iname "$WALL_NAME.webp" \) 2>/dev/null | head -1)
if [ -n "$wall_src" ]; then
  cp -f "$wall_src" "$HOME/Pictures/Wallpapers/"
  echo "==> Wallpaper: $(basename "$wall_src") copied to ~/Pictures/Wallpapers"
elif [ -z "$(find "$HOME/Pictures/Wallpapers" -maxdepth 1 -type f 2>/dev/null | head -1)" ]; then
  FAILED+=("wallpaper: put $WALL_NAME.jpg / .png / .webp in ~/Downloads (or any image in ~/Pictures/Wallpapers) and run the script again")
fi

# ------------------------------------------------------------
# 13c) Cursor everywhere (Hyprland, XWayland, GTK) + portals (faster app start)
# ------------------------------------------------------------
mkdir -p "$HOME/.icons/default" "$HOME/.local/share/icons/default" "$CFG/xdg-desktop-portal"
printf '[Icon Theme]\nName=Default\nInherits=Bibata-Modern-Ice\n' | tee "$HOME/.icons/default/index.theme" > "$HOME/.local/share/icons/default/index.theme"
if [ ! -d /usr/share/icons/Bibata-Modern-Ice ] && [ ! -d "$HOME/.icons/Bibata-Modern-Ice" ]; then
  FAILED+=("cursor theme Bibata-Modern-Ice not found: yay -S bibata-cursor-theme")
fi
# without this, apps wait for portal backends that do not exist and open slowly
cat > "$CFG/xdg-desktop-portal/hyprland-portals.conf" <<'EOF'
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser=gtk
EOF

# ------------------------------------------------------------
# 13d) Themes: palettes + switcher. The Tokyo Night files written above are kept as the
#      "base"; switching a theme recolors a copy of them. Wallpaper is never touched.
# ------------------------------------------------------------
mkdir -p "$CFG/themes"
cat > "$CFG/themes/tokyonight.palette" <<'EOF'
LABEL="Tokyo Night"
VSCODE="Tokyo Night"
BG=1a1b26
BG_DARK=16161e
DEEP=0e0e14
SURFACE=24283b
SURFACE2=2b3049
LINE=292e42
DIM=414868
FG=c0caf5
MUTED=565f89
BLUE=7aa2f7
PURPLE=bb9af7
CYAN=7dcfff
GREEN=9ece6a
RED=f7768e
ORANGE=ff9e64
YELLOW=e0af68
EOF
cat > "$CFG/themes/monochrome.palette" <<'EOF'
LABEL="Monochrome"
VSCODE="Default Dark Modern"
BG=0c0c0c
BG_DARK=090909
DEEP=000000
SURFACE=1a1a1a
SURFACE2=262626
LINE=333333
DIM=4d4d4d
FG=e8e8e8
MUTED=8c8c8c
BLUE=f2f2f2
PURPLE=c4c4c4
CYAN=a6a6a6
GREEN=dadada
RED=ff6b6b
ORANGE=bfbfbf
YELLOW=e0e0e0
EOF

# only these two themes exist: remove old ones from earlier installs
for f in "$CFG/themes"/*.palette; do
  case "${f##*/}" in tokyonight.palette|monochrome.palette) ;; *) rm -f "$f" ;; esac
done

cat > "$CFG/themes/files.list" <<'EOF'
.config/waybar/style.css
.config/rofi/config.rasi
.config/rofi/quick.rasi
.config/rofi/music.rasi
.config/eww/eww.scss
.config/hypr/hyprland.lua
.config/hypr/hyprlock.conf
.config/hypr/hyprlock-colors.conf
.config/mako/config
.config/kitty/colors.conf
.config/starship.toml
.config/fastfetch/config.jsonc
.config/btop/themes/tokyonight.theme
.config/cava/config
.config/gtk-3.0/gtk.css
.config/gtk-4.0/gtk.css
.local/bin/quick-settings
.local/bin/music-widget
EOF

cat > "$BIN/theme-switch" <<'SCRIPT'
#!/usr/bin/env bash
# theme-switch <name> : changes the colors of EVERYTHING (Hyprland, Waybar, launcher, panels,
# notifications, lock screen, kitty, fish, starship, fastfetch, btop, cava, GTK, VS Code).
# The wallpaper is never touched. Themes live in ~/.config/themes/*.palette
set -u
T="$HOME/.config/themes"; B="$T/base"
name="${1:-}"
[ -f "$T/$name.palette" ] || { echo "No such theme: $name"; echo "Available: $(ls "$T" | sed -n 's/\.palette$//p' | tr '\n' ' ')"; exit 1; }
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/theme-switch.lock"; flock -w 8 9 || exit 0   # never two switches at once

KEYS="BG BG_DARK DEEP SURFACE SURFACE2 LINE DIM FG MUTED BLUE PURPLE CYAN GREEN RED ORANGE YELLOW"
declare -A OLD NEW
# shellcheck disable=SC1090
. "$T/tokyonight.palette"; for k in $KEYS; do OLD[$k]=${!k}; done      # what the base files contain
. "$T/$name.palette";      for k in $KEYS; do NEW[$k]=${!k}; done      # what we want

dec()  { printf '%d, %d, %d' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }      # "22, 22, 30"
ansi() { printf '38;2;%d;%d;%d' "0x${1:0:2}" "0x${1:2:2}" "0x${1:4:2}"; }   # "38;2;122;162;247"
e1=(); e2=()
for k in $KEYS; do
  e1+=(-e "s/${OLD[$k]}/@@h$k@@/Ig" -e "s/$(dec "${OLD[$k]}")/@@d$k@@/g" -e "s/$(ansi "${OLD[$k]}")/@@a$k@@/g")
  e2+=(-e "s/@@h$k@@/${NEW[$k]}/g" -e "s/@@d$k@@/$(dec "${NEW[$k]}")/g" -e "s/@@a$k@@/$(ansi "${NEW[$k]}")/g")
done

# every file that contains colors: the Tokyo Night original (base) -> recolored copy
while IFS= read -r f; do
  src="$B/$f"; dst="$HOME/$f"
  [ -f "$src" ] || continue
  mkdir -p "$(dirname "$dst")"
  tmp="$dst.theme-tmp"
  sed "${e1[@]}" "$src" | sed "${e2[@]}" > "$tmp" && chmod --reference="$src" "$tmp" && mv -f "$tmp" "$dst"
done < "$T/files.list"

echo "$name" > "$T/.current"

# fish: universal variables (open terminals update live)
if command -v fish >/dev/null 2>&1; then
  fish -c "
set -U fish_color_normal ${NEW[FG]}
set -U fish_color_command ${NEW[BLUE]}
set -U fish_color_keyword ${NEW[PURPLE]}
set -U fish_color_quote ${NEW[GREEN]}
set -U fish_color_redirection ${NEW[CYAN]}
set -U fish_color_end ${NEW[ORANGE]}
set -U fish_color_error ${NEW[RED]}
set -U fish_color_param ${NEW[FG]}
set -U fish_color_comment ${NEW[MUTED]}
set -U fish_color_operator ${NEW[CYAN]}
set -U fish_color_escape ${NEW[CYAN]}
set -U fish_color_autosuggestion ${NEW[MUTED]}
set -U fish_color_cancel ${NEW[RED]}
set -U fish_color_selection --background=${NEW[SURFACE]}
set -U fish_color_search_match --background=${NEW[SURFACE]}
set -U fish_pager_color_progress ${NEW[MUTED]}
set -U fish_pager_color_prefix ${NEW[CYAN]}
set -U fish_pager_color_completion ${NEW[FG]}
set -U fish_pager_color_description ${NEW[MUTED]}
set -U fish_pager_color_selected_background --background=${NEW[SURFACE]}
" >/dev/null 2>&1 || true
fi

# VS Code theme name (only if settings.json is plain JSON)
VS="$HOME/.config/Code/User/settings.json"
if command -v jq >/dev/null 2>&1 && [ -f "$VS" ] && jq empty "$VS" 2>/dev/null; then
  tmp=$(mktemp); jq --arg t "$VSCODE" '. + {"workbench.colorTheme": $t}' "$VS" > "$tmp" && mv "$tmp" "$VS"
fi

# the installer sets THEME_NO_RELOAD: it restarts things itself
[ -n "${THEME_NO_RELOAD:-}" ] && exit 0

# ---- live reload ----
hyprctl reload >/dev/null 2>&1 || true
# "9>&-" = the new Waybar must NOT inherit the lock (that was why a 2nd switch silently did nothing)
if pgrep -x waybar >/dev/null; then pkill -x waybar; sleep 0.15; setsid waybar 9>&- >/dev/null 2>&1 & fi
makoctl reload >/dev/null 2>&1 || true
if pgrep -x eww >/dev/null; then eww reload >/dev/null 2>&1 || true; fi
pkill -SIGUSR1 -x kitty 2>/dev/null || true
pkill -SIGUSR2 -x cava 2>/dev/null || true
notify-send -a theme -i preferences-desktop-theme "Theme" "$LABEL" >/dev/null 2>&1 || true
exit 0
SCRIPT

cat > "$BIN/theme-menu" <<'SCRIPT'
#!/usr/bin/env bash
# theme-menu: the "Themes" tab of the launcher (rofi script mode). Pick a row = the whole UI changes.
T="$HOME/.config/themes"
if [ -n "${ROFI_INFO:-}" ] && [ -f "$T/$ROFI_INFO.palette" ]; then
  setsid "$HOME/.local/bin/theme-switch" "$ROFI_INFO" >/dev/null 2>&1 &
  exit 0
fi
printf '\0prompt\x1fTheme\n'
printf '\0markup-rows\x1ftrue\n'
cur=$(cat "$T/.current" 2>/dev/null)
for f in "$T"/*.palette; do
  n=$(basename "$f" .palette)
  ( . "$f"
    mark=""; [ "$n" = "$cur" ] && mark="   ✓"
    printf '<span foreground="#%s">●</span> <span foreground="#%s">●</span> <span foreground="#%s">●</span> <span foreground="#%s">●</span>   %s%s\0info\x1f%s\n' \
      "$BLUE" "$PURPLE" "$CYAN" "$GREEN" "$LABEL" "$mark" "$n" )
done
SCRIPT
chmod +x "$BIN/theme-switch" "$BIN/theme-menu"

# snapshot the freshly written (Tokyo Night) files as the base ...
BASE="$CFG/themes/base"
while IFS= read -r f; do
  [ -f "$HOME/$f" ] || continue
  mkdir -p "$BASE/$(dirname "$f")"
  cp -p "$HOME/$f" "$BASE/$f"
done < "$CFG/themes/files.list"
# ... and apply the theme you were using (Tokyo Night on a first install)
cur=$(cat "$CFG/themes/.current" 2>/dev/null); [ -f "$CFG/themes/$cur.palette" ] || cur=tokyonight
THEME_NO_RELOAD=1 "$BIN/theme-switch" "$cur"
echo "$VERSION" > "$CFG/hypr-tokyo.version"

# ------------------------------------------------------------
# 14) Apply
# ------------------------------------------------------------
hyprctl reload >/dev/null 2>&1 || true
# fonts cache refresh (a stale cache slows every GTK/Pango app)
(fc-cache -f >/dev/null 2>&1 &)
# restart Waybar (a live reload can crash it, so restart instead)
pkill -x waybar 2>/dev/null || true
sleep 0.5
if [ -n "${WAYLAND_DISPLAY:-}" ] && have waybar; then
  setsid waybar >/dev/null 2>&1 &
fi
# eww: always start a FRESH daemon so it reads the new config
# (a reload silently keeps the OLD panel when the new config has an error)
if [ -n "${WAYLAND_DISPLAY:-}" ] && have eww; then
  pkill -x eww 2>/dev/null || true
  sleep 0.2
  setsid eww daemon >/dev/null 2>&1 &
  ok=0
  for _ in $(seq 1 30); do eww ping >/dev/null 2>&1 && { ok=1; break; }; sleep 0.1; done
  if [ "$ok" = 1 ]; then
    err=$(eww logs 2>/dev/null | grep -iE 'error|failed' | tail -3)
    [ -n "$err" ] && FAILED+=("eww reported: $err")
  else
    FAILED+=("eww did not start: run  eww daemon --debug  and send me the error")
  fi
fi
# wallpaper: (re)start it now (1 image = set once and exit)
pkill -f wallpaper-slideshow 2>/dev/null || true
if [ -n "${WAYLAND_DISPLAY:-}" ]; then setsid "$BIN/wallpaper-slideshow" >/dev/null 2>&1 & fi
# restart mako so the new notification style is used
pkill -x mako 2>/dev/null || true
if [ -n "${WAYLAND_DISPLAY:-}" ] && have mako; then
  setsid mako >/dev/null 2>&1 &
  # proof that notifications work (bottom-right). Nothing shows? Focus / Do Not Disturb is ON.
  ( sleep 1; notify-send -a rice -i dialog-information "Rice updated" "If you can read this, notifications work." ) >/dev/null 2>&1 &
fi
pkill -SIGUSR1 -x kitty 2>/dev/null || true

# ------------------------------------------------------------
# Done
# ------------------------------------------------------------
echo
echo "=============================================="
echo " Done ($VERSION). Now:"
echo "  1) Put wallpapers in ~/Pictures/Wallpapers"
echo "  (eww builds from the AUR: the first install can take a few minutes)"
echo "  2) Reboot, or log out and back in"
echo "  3) Check errors:  hyprctl configerrors"
echo "=============================================="
if [ "${#FAILED[@]}" -gt 0 ]; then
  echo
  echo "These need manual attention:"
  printf '  - %s\n' "${FAILED[@]}"
fi
