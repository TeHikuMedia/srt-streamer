#/usr/bin/bash
# This example takes a axia channel from rdp and records using ffmpeg

SOURCE_IP=$(python3 calc_ip.py $AXIA_PORT)
sed "s/SOURCE_IP/$SOURCE_IP/" source.sdp > /tmp/stream_to_ice.sdp

cat /tmp/stream_to_ice.sdp

# # Uncomment for local testing
# ffmpeg \
#     -loglevel debug \
#     -i https://icecast.kaitaia.iwi.radio/axia_k8_test \
#     -max_delay 500 \
#     -c:a libopus \
#     -b:a 96K \
#     -vn \
#     -f segment -segment_time 1800 -segment_atclocktime 1 -segment_format ogg -strftime 1 \
#     "/data/%Y-%m-%d-%H%M.ogg"

ffmpeg \
    -rtsp_transport tcp \
    -protocol_whitelist file,rtp,udp \
    -buffer_size 1024000 \
    -i /tmp/stream_to_ice.sdp \
    -max_delay 500 \
    -c:a libopus \
    -b:a 96K \
    -vn \
    -f segment -segment_time 1800 -segment_atclocktime 1 -segment_format ogg -strftime 1 \
    "/data/%Y-%m-%d-%H%M.ogg"
