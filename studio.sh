#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/swift.sh
mkdir -p docs/media Preview
swiftc "${swift_flags[@]}" -O "${rendering[@]}" Sources/Mac/WorldPropLayer.swift Tools/*.swift -o .build/studio

export_movie() {
    local output=$1 resolution=$2
    shift 2
    .build/studio "$@" | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra \
        -s:v "$resolution" -framerate 60 -i pipe:0 \
        -vf "scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p" \
        -c:v libx264 -preset fast -crf 16 -an -colorspace bt709 -color_primaries bt709 \
        -color_trc bt709 -movflags +faststart ".build/$output.mp4"
}
render_track() {
case "${1:-poses}" in
    art) .build/studio --art
         iconutil -c icns .build/Mikan.iconset -o Resources/Mikan.icns ;;
    cats) .build/studio --cats ;;
    hover) export_movie Mikan-Hover 1280x720 --hover-movie "$version"
           mv .build/Mikan-Hover.mp4 Preview/ ;;
    focus) .build/studio --focus "$version"
           cp "Preview/Focus-$version.png" docs/media/focus.png ;;
    visits) export_movie visits 1200x830 --visits "$version"
            cp "Preview/Visits-$version.png" docs/media/visits.png
            mv .build/visits.mp4 docs/media/ ;;
    glance) export_movie glance 1264x884 --glance
            mv .build/glance.mp4 docs/media/ ;;
    film|ginkgo)
        track=mikan
        if [[ "$1" == ginkgo ]]; then track=ginkgo; fi
        export_movie "$track" 1280x720 "--$1"
        mv ".build/$track.mp4" docs/media/ ;;
    keys) .build/studio --keys "$version"
          cp ".build/keys-$version.png" "Preview/Keys-$version.png" ;;
    rebound) export_movie rebound 1080x720 --rebound
             mv .build/rebound.mp4 docs/media/ ;;
    privacy) export_movie privacy 1080x600 --privacy
             mv .build/privacy.mp4 docs/media/ ;;
    gestures|finds)
        if [[ "$1" = gestures ]]; then resolution=1152x744; else resolution=1320x764; fi
        export_movie "$1" "$resolution" "--$1"
        mv ".build/$1.mp4" docs/media/
        if [[ "$1" = finds ]]; then cp .build/finds-poster.png docs/media/finds.png
        else
            ffmpeg -loglevel error -y -i docs/media/gestures.mp4 -filter_complex \
                "fps=20,scale=864:-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
                -loop 0 docs/media/gestures.gif
        fi ;;
    pursuit|practice|ledge)
        if [[ "$1" = pursuit ]]; then resolution=1512x982; else resolution=960x540; fi
        export_movie "$1" "$resolution" "--$1"
        mv ".build/$1.mp4" docs/media/ ;;
    cover|life)
        if [[ "$1" = cover ]]; then resolution=1024x320; else resolution=960x304; fi
        .build/studio "--$1" | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra \
            -s:v "$resolution" -framerate 25 -i pipe:0 -filter_complex \
            "split[a][b];[a]palettegen=reserve_transparent=1[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
            -loop 0 ".build/$1.gif"
        mv ".build/$1.gif" docs/media/ ;;
    follow|play|steps)
        case "$1" in follow) track=Follow ;; play) track=Interact ;; steps) track=Steps ;; esac
        export_movie "$track" 896x704 "--$1" "蜜柑  $version"
        mv ".build/$track.mp4" Preview/ ;;
    activities)
        export_movie Activities 896x704 --activities --movie
        mv .build/Activities.mp4 Preview/ ;;
    bird-loop|sulk-loop)
        track="${1%-loop}"
        .build/studio "--$track" --movie --clean | ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra \
            -s:v 1280x720 -framerate 60 -i pipe:0 -filter_complex \
            "fps=20,scale=560:-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
            -loop 0 ".build/$track.gif"
        mv ".build/$track.gif" ".build/$track.png" docs/media/ ;;
    bird)
        export_movie Mikan-Bird 1280x720 --bird --movie
        mv .build/Mikan-Bird.mp4 Preview/ ;;
    sulk)
        export_movie Mikan-Sulk 1280x720 --sulk --movie
        mv .build/Mikan-Sulk.mp4 Preview/ ;;
    together)
        export_movie Mikan-2.5 1280x720 --together --movie
        mv .build/Mikan-2.5.mp4 Preview/ ;;
    bench) .build/studio --benchmark ;;
    poses) .build/studio ;;
    *) echo "Usage: ./studio.sh {art|cats|film|ginkgo|cover|life|keys|hover|focus|glance|gestures|finds|privacy|rebound|pursuit|practice|ledge|visits|activities|follow|play|steps|bird|bird-loop|sulk|sulk-loop|together|bench|poses}" >&2; exit 2 ;;
esac
}

if (( $# == 0 )); then set -- poses; fi
for track_name in "$@"; do render_track "$track_name"; done
