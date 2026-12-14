# Axia Livewire AoiP to Icecast2, Recordings, etc.

Stream an Axia Livewire AoIP source to icecast2. Or record a livewire source to disk.

## tl;dr

*Axia to Icecast*
```bash
docker pull kmahelona/axia-to-icecast
docker run -d \
  --restart always \
  --network="host" \
  --name axia_to_icecast \
  -e AXIA_PORT=16701 \
  -e ICE_USER=source \
  -e ICE_URL=address \
  -e ICE_MNT=mount_name \
  -e ICE_PASS=pass \
  -e ICE_PORT=8000 \
  kmahelona/axia-to-icecast
```

*Record Axia to Disk*
```bash
docker pull kmahelona/axia-to-icecast
docker run -d \
  --restart always \
  --network="host" \
  --name axia_to_icecast \
  -e AXIA_PORT=16701 \
  --volume ./data:/data/ \
  kmahelona/axia-to-icecast record_stream.sh
```

What's happening:
1. Pull the docker
2. Run the docker with environment variables. Run as a daemon and tell docker to always restart it, essentially always running on reboots and failures.
3. Tested on Ubuntu and raspian (debian). I could not get docker on Windows to access the Axia network even with `--network="host"`.


## Network Configuration
It's important to properly connect your linux machine to the Axia audio network. Here's a copy of 
our netplan for the ethernet device (eno2) connected to our Axia network.

```yaml
network:
  version: 2
  renderer: networkd
  ethernets:
    eno2:
      dhcp6: no
      # Static IP, so dhcp is turned off
      dhcp4: no
      # This is the static IP for your linux machine.
      # The /24 is the subnet
      addresses:
        - 11.22.123.52/24
      # You need to set routes, otherwise you might have a
      # situation where the linux machine tries to access
      # the internet through your axia network, which for us
      # doesn't work
      # via: this is the gateway
      # to: think of this as a catch all for your IP addresses
      # in this case, we want our machine to send all IPs 
      # in the range 11.22.123.0/24 to the gateway 11.22.123.99
      # metric: sets a priority
      routes:
        - to: 11.22.123.0/24
          via: 11.22.123.99
          metric: 200
        # Here we want all the possible IP addresses for the
        # axia multicast IPs.
        - to: 239.192.0.0/16
          via: 11.22.123.99
          metric: 200
        # To SEND multicast RTP packets to the Axia network, we have
        # to set the scope to link.
        - to: 239.192.0.0/16
          scope: link
```
For more info on the IP addresses that Livewire use, see [here](https://github.com/anthonyeden/Axia-Livewire-Stream-Address-Helper).



# Kubernetes
We'd like to run a few raspberry pi's attached to a cluster (we use https://k0sproject.io/) that can send Livewire audio to destinations (e.g. icecast2) and have some redundancy. In order to do this we need to install [multus-cni](https://github.com/k8snetworkplumbingwg/multus-cni) which allows us to attach specific nics to a pod. In our case, we used the lightweight version since we really only need this for Livewire (for now).

Specifically, we have a USB ethernet adapter attached to a rpi 5, because its nic is being used for the main k8 network. This shows up as eth1 for the pi, and it's attached to our network switch for our AoIP network. Below is the config that closely resembles the netplan above, but uses macvlan.

```yaml
apiVersion: "k8s.cni.cncf.io/v1"
kind: NetworkAttachmentDefinition
metadata:
   name: axia-network-config
spec:
   config: |
      {
         "cniVersion": "0.3.0",
         "ipam": {
            "addresses": [
               {
                  "address": "11.22.123.57/24",
                  "gateway": "11.22.123.99"
               }
            ],
            "routes": [
               {
                  "dst": "11.22.123.0/24",
                  "gw": "11.22.123.99"
               },
               {
                  "dst": "239.192.0.0/16",
                  "gw": "11.22.123.99"
               }
            ],
            "type": "static"
         },
         "master": "eth1",
         "mode": "bridge",
         "type": "macvlan"
      }
```

With that config, we can attach that network do a pod. We also need to specify specific node(s) that actually have this interface attached to the axia network. Below is an example pod running with the correct network settings.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: axia-to-icecast
  annotations:
    k8s.v1.cni.cncf.io/networks: axia-network-config          
spec:
  affinity:
    nodeAffinity:
      requiredDuringSchedulingIgnoredDuringExecution:
        nodeSelectorTerms:
        - matchExpressions:
          - key: kubernetes.io/hostname
            operator: In
            values:
            - rpi-node
  containers:
  - name: axia-to-icecast
    image: kmahelona/axia-to-icecast:latest
    resources:
      limits:
        cpu: 500m
        memory: 500M
    env:
      - name: AXIA_PORT 
        value: '16701'
      - name: ICE_USER
        value: source
      - name: ICE_URL 
        value: my.icecast.com
      - name: ICE_MNT
        value: mount
      - name: ICE_PASS
        value: pass
      - name: ICE_PORT
        value: '8000'
```

# Testing notes
1. Alpine based docker seems to run better than Ubuntu, but that could have probably been fixed with better thread queue/buffering (see below)
1. Even the alpine image was dropping RTP packets when running via k8s. So I increased `thread_queue_size` and `buffer_size` for ffmpeg and no longer dropping RTP packets!


# Inspiration / Helpful Links

- https://github.com/kylophone/xplay
- https://github.com/kylophone/a-look-at-livewire
- https://mediarealm.com.au/articles/open-source-broadcast-software-github/
- https://support.telosalliance.com/article/ewmogdoltp-calculating-a-multicast-address-from-livewire-channel-number
- Tricks to getting the rtp settings right https://github.com/openbroadcaster/obplayer/blob/48bdb82a46281d81b6dea5c4a9100edeb3a738ed/obplayer/streamer/rtsp.py#L54

