# Car telemetry

From the car's OBD-II port to the Grafana Car dashboard. Install the server side first:
`car_uploader` in LLDAP ([secsvcs](./secsvcs.md#networking), Setup LLDAP), then copyparty
and car_ingest ([websvcs](./websvcs.md)).

```mermaid
flowchart LR
    obd["vLinker MC+ (ELM327)<br/>or WiCAN Pro"] -- BLE --> app["BT Courier<br/>on the phone"]
    app -- "HTTP PUT .jsonl.gz<br/>as car_uploader" --> cp["copyparty /car<br/>files.janedoe.com"]
    cs["Car Scanner .brc"] -- "upload in the web UI" --> cp
    cp --> ci["car_ingest on websvcs<br/>(every 15 min)"]
    ci --> vm["VictoriaMetrics"] --> gr["Grafana: Car"]
```

- BT Courier ([babraham123/bt-courier-android](https://github.com/babraham123/bt-courier-android))
  reads the adapter over Bluetooth LE and uploads batches; copyparty keeps every upload as the
  long-term archive.
- car_ingest ([babraham123/car-ingest](https://github.com/babraham123/car-ingest)) imports each
  file once, at the samples' original times, labelled with its `car` and `trip`.
- Each file's car comes from its source through `cars.sources` in `vars.yml`: a batch's adapter
  (`elm327_<MAC>` or `wican_<MAC>`) or a Car Scanner recording's VIN. A file from an unmapped
  source waits in `/car` until it is mapped.
- VictoriaMetrics keeps 14 days; a file older than that can no longer be
  imported.

## Install BT Courier

- Install [Obtainium](https://github.com/ImranR98/Obtainium) on the phone (Android 12+)
- Obtainium >> Add app >> URL `https://github.com/babraham123/bt-courier-android`
  - Turn on "Include prereleases": every 0.x release is a pre-release, and Obtainium finds nothing
    without it
- Install; accept the unknown-sources prompt and Play Protect's "Install anyway"
- Obtainium checks for updates in the background

## Pair the adapter

vLinker MC+ or another ELM327 adapter over BLE:

- Force-stop the vLinker app and any other OBD app: the adapter serves one app at a time
- Ignition on, adapter in the OBD-II port
- BT Courier >> Pair device >> OBD-II scanner (ELM327); pick the adapter (`vLinker…`)
- Vehicle profile: the car's (Kia: EV6), or Generic for a car without one. To change it later,
  forget the adapter and pair it again
- Test connection: expect the adapter version (`ELM327 v2.2`) and the car battery voltage

A WiCAN Pro instead: firmware `dev-v6`, BLE on, data logger on with params format `jsonl`. Pair
device >> WiCAN Pro, enter its passkey when Android asks; Test connection shows its firmware.

## Upload target

BT Courier >> Settings >> Upload targets >> add:

- Name: `homelab`; Send with: HTTP PUT
- Upload URL: `https://files.janedoe.com/car/`
- Upload gzip-compressed: on; File format: JSON Lines
- Authentication: Basic, Username `car_uploader`, Password: its LLDAP password
- Upload over mobile data: on, or uploads wait for Wi-Fi

`car_uploader` can only `PUT`/`POST` under `/car/` (Authelia, one factor) and only write there
(copyparty); see [security](../security.md).

## Sync while driving

An ELM327 adapter stores nothing: values exist only while the phone polls it, in a drive session.

- BT Courier >> Settings >> Keep syncing while driving: on
- Car head unit: the car's Bluetooth. Connecting it starts a session; it shows as a "Drive session"
  notification with Stop
- Sync every 2 min, End after no new data for 10 min, Longest session 3 h (the defaults)
- The session ends when the head unit disconnects (after one last round), no values arrive for the
  idle time, or Stop is pressed

A WiCAN Pro logs on its own; the app pulls its log when it comes in range, periodically, and on
Sync now.

## Map the car

The first upload from a new adapter waits for its source in `cars.sources`. car_ingest logs it
every run:

```bash
ssh -t manualadmin@websvcs 'sudo journalctl -u car_ingest --since -1h' | grep 'wait for'
# 12 files wait for elm327_AA_BB_CC_DD_EE_03 in the car sources
```

- Add the source to `vars.yml`, with a short lowercase car name as the label:

```yaml
cars:
  sources:
    elm327_AA_BB_CC_DD_EE_03: ev6
```

- Deploy, then reinstall car_ingest; the next run imports the waiting files:

```bash
tools/deploy_src.sh
ssh -t manualadmin@websvcs 'sudo /root/homelab-rendered/src/nodes/websvcs/install_svcs.sh car_ingest'
```

- The id is the adapter's, not the car's: moving the adapter to another car means editing the map
- The `CarFilesWaiting` alert fires when a file has waited a day

## Car Scanner recordings

- Car Scanner >> the recording >> share the `.brc` file
- Upload it at `https://files.janedoe.com/car/` (needs `files_admin`)
- Its source is the car's VIN (its Car Scanner car name when the car reports none); map the VIN as
  above. Its trip is the file name, Car Scanner's start time

## Check

- Grafana >> Car: pick the car and a trip. Drive, Battery and Engine each show only when they have
  data for that car: an EV shows Battery, a petrol car Engine, a hybrid both. Ingest always shows
- Run an import now instead of waiting for the timer:

```bash
ssh -t manualadmin@websvcs 'sudo systemctl start car_ingest.service'
ssh -t manualadmin@websvcs 'sudo journalctl -u car_ingest -n 30'
```

## Troubleshooting

| Symptom | Cause, fix |
| --- | --- |
| Waiting files > 0, `CarFilesWaiting` | The source isn't in `cars.sources`: [map the car](#map-the-car) |
| Imported files: `failed` | The file is in `/var/opt/copyparty/data/car/failed/`; the log says why. Its sha256 is recorded, so the same file is skipped later: to retry it, delete its line from `/var/lib/car_ingest/state` and move it back to `/car` |
| Imported files: `too_old` | Its oldest sample is past the retention; it can't be imported |
| BT Courier upload line says `FAILED` | 401/403: the `car_uploader` password or its Authelia rule. A refused re-upload is copyparty's duplicate check, which is fine |
| No values during a drive | Keep syncing while driving is off, the car head unit isn't set, or another OBD app holds the adapter |
| Engine or Battery row missing | The vehicle profile doesn't poll those values: Generic has no battery values, an EV profile no engine values |
| Diagnostics | BT Courier >> Save log… exports the app log; it holds trips and addresses, so don't share it |
