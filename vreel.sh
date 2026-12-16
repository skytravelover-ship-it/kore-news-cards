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
const clips=(p.video.clips||[{file:p.video.file,start:p.video.start||0,dur:p.video.dur||0}]).map(c=>[c.file,c.start||0,c.dur||0,c.x==null?0.5:c.x].join("@")).join(";");
console.log(clips, p.video.vol==null?0.9:p.video.vol, sc.map(s=>s.join(":")).join(","));
' "$lang" "$id")
[ "$info" = NOVIDEO ] && { echo "$lang/$id: video 필드 없음"; exit 1; }
read vclips vvol scenes <<< "$info"
vfile="$vclips"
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
# 1) 현장 영상 이어 붙이기 (반복 없음). 클립마다 세로로 채워 자르고 소리 유지, 소리 없으면 무음.
#    영상 합계가 장면보다 짧으면 마지막 프레임을 멈춰 채운다 (반복 재생 금지).
bin=(); bf=""; k=0
IFS=';' read -ra cl <<< "$vclips"
for c in "${cl[@]}"; do
  IFS='@' read -r cf cs cd cx <<< "$c"; f="$SRC/assets/videos/$cf"
  [ "$cd" = 0 ] && cd=$(node -e "console.log(Math.max(0.5,$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")-$cs).toFixed(2))")
  bin+=(-ss "$cs" -t "$cd" -i "$f")
  if [ -n "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$f" | head -1)" ]; then
    bf+="[$k:a]aresample=44100,aformat=channel_layouts=stereo,apad,atrim=0:$cd[a$k];"
  else bf+="anullsrc=r=44100:cl=stereo,atrim=0:$cd[a$k];"; fi
  bf+="[$k:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920:(iw-1080)*$cx:(ih-1920)/2,setsar=1,fps=30,trim=0:$cd,setpts=PTS-STARTPTS[v$k];"
  k=$((k+1))
done
cat=""; for ((i=0;i<k;i++)); do cat+="[v$i][a$i]"; done
ffmpeg -nostdin -y -loglevel error "${bin[@]}" -filter_complex "${bf}${cat}concat=n=$k:v=1:a=1[cv][ca];[cv]tpad=stop_mode=clone:stop_duration=$total[ov];[ca]apad,volume=$vvol,afade=t=out:st=$(node -e "console.log($total-0.6)"):d=0.6[oa]" \
  -map "[ov]" -map "[oa]" -t "$total" -c:v libx264 -pix_fmt yuv420p -r 30 -b:v 10M -c:a aac -b:a 160k "$dir/bg.mp4"
# 2) 자막 얹기
ffmpeg -nostdin -y -loglevel error -i "$dir/bg.mp4" "${inputs[@]}" \
  -filter_complex "[0:v]null[bg];${filters%;}" -map "$chain" -map 0:a \
  -t "$total" -c:v libx264 -profile:v high -pix_fmt yuv420p -r 30 -b:v 8M -c:a copy -movflags +faststart \
  "out/$lang/$id/reel.mp4"
# 격자 표지: 영상 첫 장면 + 글자
ffmpeg -nostdin -y -loglevel error -ss 0.8 -i "out/$lang/$id/reel.mp4" -frames:v 1 -q:v 2 "out/$lang/$id/reel_cover.jpg"
echo "out/$lang/$id/reel.mp4 (${total}s, 영상 $vfile)"
