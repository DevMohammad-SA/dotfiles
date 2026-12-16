#!/usr/bin/env bash
# Prints discrete GPU utilization (AMD amdgpu sysfs or NVIDIA nvidia-smi) as JSON.
# Outputs {"text":""} on iGPU-only machines (e.g., ThinkPad T470) so Waybar hides the module.

read_val() { cat "$1" 2>/dev/null || echo 0; }

severity_class() {
  if [ "$1" -ge 90 ]; then
    echo "critical"
  elif [ "$1" -ge 70 ]; then
    echo "warning"
  else
    echo "normal"
  fi
}

# 1. Check AMD GPU (amdgpu sysfs)
device=""
for f in /sys/class/drm/card*/device/gpu_busy_percent; do
  [ -e "$f" ] || continue
  device=${f%/gpu_busy_percent}
  break
done

if [ -n "$device" ]; then
  usage=$(cat "$device/gpu_busy_percent")
  class=$(severity_class "$usage")

  vram_used=$(read_val "$device/mem_info_vram_used")
  vram_total=$(read_val "$device/mem_info_vram_total")
  hwmon=$(echo "$device"/hwmon/hwmon* | awk '{print $1}')
  temp_edge=$(read_val "$hwmon/temp1_input")
  temp_junction=$(read_val "$hwmon/temp2_input")
  power=$(read_val "$hwmon/power1_average")
  [ "$power" -gt 0 ] || power=$(read_val "$hwmon/power1_input")
  sclk=$(awk '/\*/ { print $2 }' "$device/pp_dpm_sclk" 2>/dev/null)

  tooltip=$(awk -v u="$usage" -v vu="$vram_used" -v vt="$vram_total" \
    -v te="$temp_edge" -v tj="$temp_junction" -v p="$power" -v clk="${sclk:-n/a}" \
    'BEGIN {
            printf "GPU %s%%  ·  %s\\n", u, clk
            if (vt > 0) printf "VRAM %.1f / %.1f GiB\\n", vu / 1073741824, vt / 1073741824
            printf "Temp %d°C edge  ·  %d°C junction\\n", te / 1000, tj / 1000
            printf "Power %.0f W", p / 1e6
        }')

  printf '{"text":"󰢮 %s%%","tooltip":"%s","class":"%s"}\n' "$usage" "$tooltip" "$class"
  exit 0
fi

# 2. Check NVIDIA GPU (nvidia-smi fallback)
if command -v nvidia-smi >/dev/null 2>&1; then
  stats=$(nvidia-smi --query-gpu=utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw,clocks.gr --format=csv,noheader,nounits 2>/dev/null | head -n1)
  if [ -n "$stats" ]; then
    IFS=',' read -r usage vu vt temp power clk <<<"$stats"
    usage=$(echo "$usage" | xargs)
    class=$(severity_class "$usage")
    tooltip=$(awk -v u="$usage" -v vu="$(echo "$vu" | xargs)" -v vt="$(echo "$vt" | xargs)" \
      -v t="$(echo "$temp" | xargs)" -v p="$(echo "$power" | xargs)" -v c="$(echo "$clk" | xargs)" \
      'BEGIN {
                printf "GPU %s%%  ·  %s MHz\\n", u, c
                if (vt > 0) printf "VRAM %.1f / %.1f GiB\\n", vu / 1024, vt / 1024
                printf "Temp %s°C\\n", t
                printf "Power %.0f W", p
            }')
    printf '{"text":"󰢮 %s%%","tooltip":"%s","class":"%s"}\n' "$usage" "$tooltip" "$class"
    exit 0
  fi
fi

# 3. No discrete GPU detected (Intel iGPU, etc.) -> hide completely
echo '{"text":""}'
