# app version: the bottom 210 px of each panel sit under the solid part of the shade, so they are cut.
# 1080x1920 = four 540x960 panels, which stays inside the H.264 level 4.0 limit common phones support.
ffmpeg -v error -y -framerate 30 -i "$1/%04d.jpg" -filter_complex "[0]split=2[a][b];[a]crop=1080:960:0:0[t];[b]crop=1080:960:0:1170[u];[t][u]vstack,noise=c0s=2:allf=t,format=yuv420p" -c:v libx264 -preset slow -crf 25 -maxrate 4M -bufsize 4M -bf 2 -tune film -profile:v high -level 4.0 -g 30 -movflags +faststart -an "$2"
