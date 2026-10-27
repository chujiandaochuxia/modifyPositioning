#!/bin/bash
#
# randomize_location_area.sh
# ---------------------------------------------------------------------------
# 在「多个坐标点围成的区域」内随机取一个点，写回 Location.gpx 的 <wpt> 行。
# 每次运行（每次 Cmd+R）都会换一个新坐标。
#
# ★★★ 你只需要改下面两处：POINTS 和 MODE ★★★
#
#   POINTS —— 区域的角点，格式 "经度,纬度"，每行一个。
#             顺序随便填，脚本会自动整理成「绕区域一圈」的正确顺序
#             （见 AUTO_SORT）。
#
#   MODE   —— polygon = 在多边形内部均匀取点（推荐）
#             bbox    = 在最小外接矩形内取点（更简单，但矩形四角会
#                       落在多边形外面）
#
# 用法：
#   ./randomize_location_area.sh                    # 默认改 modifyPositioning/Location.gpx
#   ./randomize_location_area.sh /path/to/xxx.gpx   # 指定其它 GPX 文件
#
# 只处理真正生效的 <wpt ...> 行，被 <!-- --> 注释掉的示例行不受影响。
# ---------------------------------------------------------------------------
set -euo pipefail

# ==================== 在这里改坐标区域 ====================
POINTS=(
  "121.189929,31.28029"
  "121.192416,31.278165"
  "121.195752,31.28029"
  "121.192105,31.282199"
)
MODE=polygon          # polygon | bbox
# =========================================================

# 自动把角点按「绕区域中心一圈」排序。
# 凸多边形（打卡围栏基本都是）请保持 1，顺序填错也不会算错。
# 只有区域是凹多边形时才需要改成 0，严格按 POINTS 的顺序连线。
AUTO_SORT=1

DIGITS=6              # 写回 GPX 时保留的小数位

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
GPX="${1:-$SCRIPT_DIR/modifyPositioning/Location.gpx}"

if [ ! -f "$GPX" ]; then
  echo "❌ 找不到 GPX 文件：$GPX" >&2
  exit 1
fi

# ---- 参数校验 ----
if [ "${#POINTS[@]}" -lt 3 ]; then
  echo "❌ 至少需要 3 个坐标点，当前只有 ${#POINTS[@]} 个" >&2
  exit 1
fi

for p in "${POINTS[@]}"; do
  if ! [[ "$p" =~ ^[+-]?[0-9]+(\.[0-9]+)?,[+-]?[0-9]+(\.[0-9]+)?$ ]]; then
    echo "❌ 坐标格式不对，应为「经度,纬度」，当前是：$p" >&2
    exit 1
  fi
done

case "$MODE" in
  polygon|bbox) ;;
  *) echo "❌ MODE 只能是 polygon 或 bbox，当前是：$MODE" >&2; exit 1 ;;
esac

case "$AUTO_SORT" in
  0|1) ;;
  *) echo "❌ AUTO_SORT 只能是 0 或 1，当前是：$AUTO_SORT" >&2; exit 1 ;;
esac

# ---- 把角点整理成绕区域一圈的顺序 ----
if [ "$AUTO_SORT" = "1" ] && [ "${#POINTS[@]}" -gt 2 ]; then
  EFF_POINTS="$(printf '%s\n' "${POINTS[@]}" | perl -ne '
    next unless /\S/;
    chomp;
    my ($x, $y) = split /,/;
    push @p, [ $x + 0, $y + 0, $_ ];
    END {
      my $n = scalar @p;
      my $lat = 0;
      $lat += $_->[1] for @p;
      $lat /= $n;
      # 经度按 cos(lat) 缩放，和纬度同量纲，角度才准
      my $k = cos($lat * 3.141592653589793 / 180);
      my ($cx, $cy) = (0, 0);
      for (@p) { $cx += $_->[0] * $k; $cy += $_->[1]; }
      $cx /= $n;
      $cy /= $n;
      my @s = sort {
        atan2($a->[1] - $cy, $a->[0] * $k - $cx)
          <=>
        atan2($b->[1] - $cy, $b->[0] * $k - $cx)
      } @p;
      print join(";", map { $_->[2] } @s), "\n";
    }
  ')"
else
  EFF_POINTS="$(IFS=';'; echo "${POINTS[*]}")"
fi

if [ -z "$EFF_POINTS" ]; then
  echo "❌ 角点整理失败，请检查 POINTS 配置" >&2
  exit 1
fi

# ---- 交给 perl 取点并写回 GPX ----
export RZ_POINTS RZ_MODE RZ_DIGITS
RZ_POINTS="$EFF_POINTS"
RZ_MODE="$MODE"
RZ_DIGITS="$DIGITS"

perl -pi -e '
  next unless /^\s*<wpt\b/;

  my @raw = split /;/, $ENV{RZ_POINTS};
  my @p   = map { my ($x, $y) = split /,/, $_; [ $x + 0, $y + 0 ] } @raw;
  my $n   = scalar @p;

  my $mean_lat = 0;
  $mean_lat += $_->[1] for @p;
  $mean_lat /= $n;
  my $k = cos($mean_lat * 3.141592653589793 / 180);

  # 经度乘 cos(lat) 换算成与纬度相当的量纲，保证面积权重和间距都正确
  my @q = map { [ $_->[0] * $k, $_->[1] ] } @p;

  my ($x, $y);

  if ($ENV{RZ_MODE} eq "bbox") {
    my ($minx, $maxx) = ($q[0][0], $q[0][0]);
    my ($miny, $maxy) = ($q[0][1], $q[0][1]);
    for my $pt (@q) {
      $minx = $pt->[0] if $pt->[0] < $minx;
      $maxx = $pt->[0] if $pt->[0] > $maxx;
      $miny = $pt->[1] if $pt->[1] < $miny;
      $maxy = $pt->[1] if $pt->[1] > $maxy;
    }
    $x = $minx + rand($maxx - $minx);
    $y = $miny + rand($maxy - $miny);
  }
  else {
    # 扇形三角剖分 (0, i, i+1) -> 按面积加权随机选一个三角形
    my (@tri, @w);
    my $sum = 0;
    for my $i (1 .. $n - 2) {
      my ($a, $b, $c) = ($q[0], $q[$i], $q[$i + 1]);
      my $ar = abs(($b->[0] - $a->[0]) * ($c->[1] - $a->[1])
                 - ($c->[0] - $a->[0]) * ($b->[1] - $a->[1]));
      push @tri, [ $a, $b, $c ];
      push @w,   $ar;
      $sum += $ar;
    }
    my ($t, $acc, $idx) = (rand($sum), 0, 0);
    for my $i (0 .. $#w) {
      $acc += $w[$i];
      if ($t <= $acc) { $idx = $i; last; }
    }
    my ($a, $b, $c) = @{ $tri[$idx] };
    # 三角形内均匀采样：重心坐标，若超出半格则镜像回三角形内
    my ($r1, $r2) = (rand(1), rand(1));
    ($r1, $r2) = (1 - $r1, 1 - $r2) if $r1 + $r2 > 1;
    $x = $a->[0] + $r1 * ($b->[0] - $a->[0]) + $r2 * ($c->[0] - $a->[0]);
    $y = $a->[1] + $r1 * ($b->[1] - $a->[1]) + $r2 * ($c->[1] - $a->[1]);
  }

  my $lon = $x / $k;
  my $lat = $y;

  s{(lat=")[^"]*(")}{ $1 . sprintf("%.*f", $ENV{RZ_DIGITS}, $lat) . $2 }e;
  s{(lon=")[^"]*(")}{ $1 . sprintf("%.*f", $ENV{RZ_DIGITS}, $lon) . $2 }e;
' "$GPX"

# ---- 输出结果 ----
CENTER="$(printf '%s\n' "$EFF_POINTS" | tr ';' '\n' \
  | awk -F',' '{ lon += $1; lat += $2; n++ } END { if (n) printf "%.6f %.6f", lon / n, lat / n }')"

NEW="$(grep -E '^[[:space:]]*<wpt' "$GPX" | head -1 \
  | sed -E 's/.*lat="([^"]*)".*lon="([^"]*)".*/\2 \1/')"

echo "✅ 已随机化：$GPX"
echo "   模式：${MODE} / 角点数：${#POINTS[@]} / 自动排序：${AUTO_SORT}"
echo "   实际使用的角点顺序（绕区域一圈）："
printf '%s\n' "$EFF_POINTS" | tr ';' '\n' | awk '{ printf "     %d. %s\n", NR, $0 }'
grep -E '^[[:space:]]*<wpt' "$GPX" | sed 's/^/   /'
awk -v c="$CENTER" -v p="$NEW" 'BEGIN {
  split(c, a, " "); split(p, b, " ");
  dx = (b[1] - a[1]) * 111320 * cos(a[2] * 3.141592653589793 / 180);
  dy = (b[2] - a[2]) * 110950;
  printf "   → 距区域中心约 %.0f 米\n", sqrt(dx * dx + dy * dy);
}'
