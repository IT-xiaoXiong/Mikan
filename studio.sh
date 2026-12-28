#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh
mkdir -p docs/media Preview
swiftc "${swift_flags[@]}" -O "${rendering[@]}" Tools/*.swift -o .build/studio

export_movie() {
    local output=$1 resolution=$2
    shift 2
    .build/studio "$@" | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra \
        -s:v "$resolution" -framerate 60 -i pipe:0 \
        -vf "scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p" \
        -c:v libx264 -preset fast -crf 16 -an -colorspace bt709 -color_primaries bt709 \
        -color_trc bt709 -movflags +faststart ".build/$output.mp4"
}
case "${1:-poses}" in
    art) .build/studio --art
         iconutil -c icns .build/Mikan.iconset -o Resources/Mikan.icns ;;
    cats) .build/studio --cats ;;
    film|ginkgo)
        track=mikan
        if [[ "$1" == ginkgo ]]; then track=ginkgo; fi
        export_movie "$track" 1280x720 "--$1"
        mv ".build/$track.mp4" docs/media/ ;;
    cover)
        .build/studio --cover | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra \
            -s:v 1024x320 -framerate 25 -i pipe:0 -filter_complex \
            "split[a][b];[a]palettegen=reserve_transparent=1[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
            -loop 0 .build/cover.gif
        mv .build/cover.gif docs/media/ ;;
    follow|play|steps)
        case "$1" in follow) track=Follow ;; play) track=Interact ;; steps) track=Steps ;; esac
        export_movie "$track" 896x704 "--$1" "蜜柑  $version"
        mv ".build/$track.mp4" Preview/ ;;
    activities)
        export_movie Activities 896x704 --activities --movie
        mv .build/Activities.mp4 Preview/ ;;
    bench) .build/studio --benchmark ;;
    poses) .build/studio ;;
    *) echo "Usage: ./studio.sh {art|cats|film|ginkgo|cover|activities|follow|play|steps|bench|poses}" >&2; exit 2 ;;
esac
