# Google Play: VpnService declaration (OurNet)

Play Console → Policy and programs → App content → **VPN service** (VpnService declaration).

## Manifest status

Already compliant, no change needed (`app/android/app/src/main/AndroidManifest.xml`):
- `.FriendVpn` service, `exported="false"`, `permission="android.permission.BIND_VPN_SERVICE"`,
  intent-filter `android.net.VpnService`.
- FriendVpn never calls `startForeground`, so no `foregroundServiceType` is needed on it
  (the system keeps a bound, established VpnService alive). If a future change makes it a
  foreground service, add `android:foregroundServiceType="systemExempted"` plus
  `FOREGROUND_SERVICE_SYSTEM_EXEMPTED`.

## Use case / category

Network tools: private device-to-device network (remote access to the user's own devices
and devices of friends they explicitly allow). Not a general-purpose VPN, no remote server,
no proxying of internet traffic.

## Description (paste)

OurNet is a serverless, end-to-end encrypted peer-to-peer app. Its optional "Friend network"
feature uses VpnService to create a private virtual network (10.77.0.0/16) between the
user's own devices and the devices of friends they explicitly allow, so they can reach
those devices directly (for example SSH, file shares, game servers or remote desktop on
their own computers), similar to a mesh/remote-access tool.

- The feature is off until the user opens Friend network and turns it on; Android's
  VPN consent dialog is shown before the interface is created.
- Only traffic addressed to 10.77.0.0/16 is routed through the interface (split tunnel).
  The default route, DNS and all other internet traffic are untouched.
- Packets travel encrypted directly between the user's devices over OurNet's peer-to-peer
  connections. There is no OurNet VPN server, and traffic is never sent to us or to any
  third party.
- OurNet does not inspect, log, sell, or redirect user traffic, does not inject ads, and
  does not use the VPN to collect personal or browsing data. Only per-device counters
  (bytes, dropped packets) are shown to the user locally for diagnostics.
- The user can turn it off in the app or in Android Settings → VPN at any time.

## Demo video (shot list, ~60–90 s, unlisted YouTube link)

1. Open OurNet → Plugins → Friend network, show the description screen.
2. Turn it on → Android's "Connection request" VPN consent dialog → OK.
3. Show the key icon in the status bar and the device list with assigned 10.77.x.x addresses.
4. Reach another of your devices through it (ping or open a service on its 10.77 address).
5. Open a normal website to show internet traffic is unaffected.
6. Turn it off in the app (and/or Settings → VPN) and show the key icon disappear.

Store the recording next to the others as `store/play-demo/vpn_demo.mp4`.

## Policy risk

Play only allows VpnService where the VPN is core functionality or an allowed exception
(remote-access/network tools qualifies). Friend network is an optional plugin, so a reviewer
may push back. Fallback: drop `.FriendVpn` from the Play build (e.g. a `play` manifest
overlay with `tools:node="remove"`) and ship it only in sideload/F-Droid builds.
