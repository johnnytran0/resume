#!/usr/bin/env bash
# Visually diff two resume PDFs page by page.
#
# Usage: scripts/visual-diff.sh BASE.pdf HEAD.pdf OUT_DIR
#
# Writes OUT_DIR/page-N.png (base | diff | head, changed pixels in red) and
# OUT_DIR/summary.md. Exits 0 whether or not the PDFs differ; exits non-zero
# only on errors.
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: $0 BASE.pdf HEAD.pdf OUT_DIR" >&2
  exit 2
fi

base_pdf=$1
head_pdf=$2
out_dir=$3
density=${DIFF_DENSITY:-150}
fuzz=${DIFF_FUZZ:-5%}

# ImageMagick 7 ships `magick`; ImageMagick 6 (Ubuntu) ships `convert`/`compare`.
if command -v magick >/dev/null 2>&1; then
  im_convert=(magick)
  im_compare=(magick compare)
else
  im_convert=(convert)
  im_compare=(compare)
fi

mkdir -p "$out_dir"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

rasterize() {
  "${im_convert[@]}" -density "$density" "$1" \
    -background white -alpha remove -alpha off \
    -colorspace sRGB -type TrueColor "PNG24:$work/$2-%d.png"
}
rasterize "$base_pdf" base
rasterize "$head_pdf" head

page_count() { find "$work" -name "$1-*.png" | wc -l | tr -d ' '; }
base_pages=$(page_count base)
head_pages=$(page_count head)
pages=$((base_pages > head_pages ? base_pages : head_pages))

summary="$out_dir/summary.md"
{
  echo "| Page | Changed pixels |"
  echo "|---|---|"
} >"$summary"

changed_pages=0
for ((i = 0; i < pages; i++)); do
  b="$work/base-$i.png"
  h="$work/head-$i.png"
  ref=$([[ -f $b ]] && echo "$b" || echo "$h")
  size=$("${im_convert[@]}" "$ref" -format '%wx%h' info:)
  # A page missing on one side is compared against a blank page.
  [[ -f $b ]] || "${im_convert[@]}" -size "$size" xc:white "PNG24:$b"
  [[ -f $h ]] || "${im_convert[@]}" -size "$size" xc:white "PNG24:$h"
  # Pad both to the same canvas so compare never fails on a size mismatch.
  for f in "$b" "$h"; do
    "${im_convert[@]}" "$f" -background white -gravity northwest -extent "$size" "PNG24:$f"
  done

  # compare exits 1 when images differ; only 2+ is an error.
  set +e
  ae=$("${im_compare[@]}" -metric AE -fuzz "$fuzz" -highlight-color red -lowlight-color white "$b" "$h" "PNG24:$work/diff-$i.png" 2>&1 >/dev/null)
  rc=$?
  set -e
  if ((rc > 1)); then
    echo "compare failed on page $((i + 1)): $ae" >&2
    exit "$rc"
  fi
  ae=${ae%% *} # IM7 prints "N (normalized)"; keep N.

  "${im_convert[@]}" "$b" "$work/diff-$i.png" "$h" \
    -bordercolor gray -border 2 +append "PNG24:$out_dir/page-$((i + 1)).png"

  [[ $ae == 0 ]] || changed_pages=$((changed_pages + 1))
  echo "| $((i + 1)) | $ae |" >>"$summary"
done

{
  echo
  if ((changed_pages == 0)); then
    echo "No visual changes."
  else
    echo "$changed_pages of $pages page(s) changed (base: $base_pages page(s), head: $head_pages page(s))."
  fi
  echo "Images in \`$out_dir/page-N.png\` show base | diff | head; changed pixels are red."
} >>"$summary"

cat "$summary"
