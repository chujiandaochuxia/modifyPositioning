#!/bin/bash
#
# randomize_location.sh
# ---------------------------------------------------------------------------
# 用途：把 Location.gpx 中生效的 <wpt lat="…" lon="…"> 那一行的
#       「最后三位小数」替换成指定范围内的随机数。
#       数值前缀原样保留，经度、纬度各有各的范围，互不影响。
#
# ★★★ 你只需要改下面 4 个数（各 3 位，取值 000–999）★★★
#
#     LAT_MIN / LAT_MAX  →  纬度最后三位的随机范围
#     LON_MIN / LON_MAX  →  经度最后三位的随机范围
#
#   例：LAT_MIN=550、LAT_MAX=999 时，
#       31.277557 的 "557" → 随机成 550~999，结果落在 31.277550 ~ 31.277999
#
#   想只随机「后两位」：把配置改成 LAT_MIN=50、LAT_MAX=99，
#   并把下面 DIGITS 设为 2 即可。
#
# 用法：
#   ./randomize_location.sh                    # 默认改本目录下 modifyPositioning/Location.gpx
#   ./randomize_location.sh /path/to/xxx.gpx   # 指定其它 GPX 文件
#
# 说明：只处理真正生效的 <wpt ...> 行，被 <!-- --> 注释掉的示例行不受影响。
# ---------------------------------------------------------------------------
set -euo pipefail

# ==================== 在这里改范围 ====================
LAT_MIN=550
LAT_MAX=999

LON_MIN=550
LON_MAX=999
# =====================================================

DIGITS=3   # 随机替换的末几位小数（3 = 后三位）

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GPX="${1:-$SCRIPT_DIR/modifyPositioning/Location.gpx}"

if [ ! -f "$GPX" ]; then
  echo "❌ 找不到 GPX 文件：$GPX" >&2
  exit 1
fi

# ---- 参数校验 ----
check_range() {
  local name="$1" min="$2" max="$3"
  local v
  for v in "$min" "$max"; do
    if ! [[ "$v" =~ ^[0-9]{1,3}$ ]]; then
      echo "❌ $name 必须是 0–999 的整数，当前写的是：$v" >&2
      exit 1
    fi
  done
  if (( min > max )); then
    echo "❌ $name 的最小值不能大于最大值：$min > $max" >&2
    exit 1
  fi
}

case "$DIGITS" in
  1) LIMIT=10 ;;
  2) LIMIT=100 ;;
  3) LIMIT=999 ;;
  *) echo "❌ DIGITS 只能是 1/2/3，当前是：$DIGITS" >&2; exit 1 ;;
esac

check_range "纬度范围 LAT_MIN/LAT_MAX" "$LAT_MIN" "$LAT_MAX"
check_range "经度范围 LON_MIN/LON_MAX" "$LON_MIN" "$LON_MAX"

if (( DIGITS < 3 )) && { (( LAT_MAX >= LIMIT )) || (( LON_MAX >= LIMIT )); }; then
  echo "❌ 当 DIGITS=$DIGITS 时，最大值必须小于 $LIMIT" >&2
  exit 1
fi

# ---- 执行替换（范围通过环境变量传给 perl，避免转义问题）----
RZ_LAT_MIN=$LAT_MIN RZ_LAT_MAX=$LAT_MAX \
RZ_LON_MIN=$LON_MIN RZ_LON_MAX=$LON_MAX \
RZ_DIGITS=$DIGITS \
perl -pi -e '
  next unless /^\s*<wpt\b/;

  my $fmt = "%0" . $ENV{RZ_DIGITS} . "d";
  my $re  = "\\d{" . $ENV{RZ_DIGITS} . "}";

  # 纬度：保留前缀，末 N 位换成 [LAT_MIN, LAT_MAX] 内随机
  my $lat_span = $ENV{RZ_LAT_MAX} - $ENV{RZ_LAT_MIN} + 1;
  s{(lat="[+-]?\d+\.\d*?)((?:$re))(")}
   { $1 . sprintf($fmt, $ENV{RZ_LAT_MIN} + int(rand($lat_span))) . $3 }ge;

  # 经度：保留前缀，末 N 位换成 [LON_MIN, LON_MAX] 内随机
  my $lon_span = $ENV{RZ_LON_MAX} - $ENV{RZ_LON_MIN} + 1;
  s{(lon="[+-]?\d+\.\d*?)((?:$re))(")}
   { $1 . sprintf($fmt, $ENV{RZ_LON_MIN} + int(rand($lon_span))) . $3 }ge;
' "$GPX"

echo "✅ 已随机化：$GPX"
echo "   纬度末${DIGITS}位范围：${LAT_MIN}–${LAT_MAX}"
echo "   经度末${DIGITS}位范围：${LON_MIN}–${LON_MAX}"
grep -E '^[[:space:]]*<wpt' "$GPX" | sed 's/^/   /'
