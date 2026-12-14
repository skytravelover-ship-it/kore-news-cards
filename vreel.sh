#!/bin/bash
# 실제 영상 릴스: 게시물에 video {file, start, credit} 가 있으면 영상 위에 글자 장면을 얹는다.
# 사용법: ./vreel.sh tr 261214-snow   → out/<lang>/<id>/reel.mp4 (reel.sh 결과를 덮어씀)
# 영상은 src/assets/videos/ 에, 출처·허락은 src/assets/videos/LICENSES.md 에 기록 (허락 없는 SNS 영상 금지)
cd "$(dirname "$0")"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
SRC="$(pwd)/src"
lang=$1; id=$2
shot() { "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
  --default-background-color=00000000 --window-size=1080,1920 --virtual-time-budget=4000 \
  --allow-file-access-from-files --screenshot="$1" "$2" >/dev/null 2>&1; }
info=$(node -e '
const fs=require("fs");global.window={};eval(fs.readFileSync("src/data.js","utf8"));
const p=window.NEWS[process.argv[1]].posts.find(x=>x.id===process.argv[2]);
if(!p||!p.video){console.log("NOVIDEO");process.exit()}
const w=(h)=>h.replace(/<[^>]+>/g,"").split(/\s+/).length;
const d=(n,min,max)=>Math.min(max,Math.max(min,n/3.6)).toFixed(1);
const lines=p.reel||p.slides[0].items;
const sc=[["hook",d(w(p.hook||p.headline),2.6,3.2)]];
lines.slice(0,3).forEach((t,i)=>sc.push(["r"+(i+1),d(w(t),2.6,3.8)]));
sc.push(["q","3.0"]);
console.log(p.video.file, p.video.start||0, p.video.vol==null?0.6:p.video.vol, sc.map(s=>s.join(":")).join(","));
' "$lang" "$id")
[ "$info" = NOVIDEO ] && { echo "$lang/$id: video 필드 없음"; exit 1; }
read vfile vstart vvol scenes <<< "$info"
dir="out/$lang/$id/reel"; mkdir -p "$dir"
inputs=(); chain="[bg]"; t=0; n=1
IFS=',' read -ra arr <<< "$scenes"
filters=""
for sd in "${arr[@]}"; do
  s=${sd%%:*}; dur=${sd##*:}
  shot "$(pwd)/$dir/v_$s.png" "file://$SRC/reel.html?lang=$lang&id=$id&scene=$s&overlay=1"
  inputs+=(-i "$dir/v_$s.png")
  end=$(node -e "console.log(($t+$dur).toFixed(2))")
  filters+="${chain}[$n:v]overlay=0:0:enable='between(t,$t,$end)'[o$n];"
  chain="[o$n]"; t=$end; n=$((n+1))
done
total=$t
src="$SRC/assets/videos/$vfile"
has_audio=$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$src" | head -1)
# 영상: 세로로 꽉 채워 자르고, 짧으면 반복, 끝에서 0.4초 어둡게
pre="[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,trim=0:$total,setpts=PTS-STARTPTS[bg];"
if [ -n "$has_audio" ]; then amap=(-map 0:a); aflt=(-af "volume=$vvol,afade=t=out:st=$(node -e "console.log($total-0.5)"):d=0.5"); else
  inputs+=(-f lavfi -t "$total" -i anullsrc=r=44100:cl=stereo); amap=(-map "$n:a"); aflt=(); fi
ffmpeg -nostdin -y -loglevel error -stream_loop -1 -ss "$vstart" -i "$src" "${inputs[@]}" \
  -filter_complex "${pre}${filters%;}" -map "$chain" "${amap[@]}" "${aflt[@]}" \
  -t "$total" -c:v libx264 -profile:v high -pix_fmt yuv420p -r 30 -b:v 8M -c:a aac -b:a 128k -movflags +faststart \
  "out/$lang/$id/reel.mp4"
# 격자 표지: 영상 첫 장면 + 글자
ffmpeg -nostdin -y -loglevel error -ss 0.8 -i "out/$lang/$id/reel.mp4" -frames:v 1 -q:v 2 "out/$lang/$id/reel_cover.jpg"
echo "out/$lang/$id/reel.mp4 (${total}s, 영상 $vfile)"
