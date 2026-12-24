# NAS container AppArmor live policy experiment

Status: prepared, not executed on the reference VM.

Question: can an individually assigned AppArmor profile be replaced at runtime to deny writes below /srv/nas, including late propagated RW mounts, without restarting the confined process or affecting a second container?

Run from the reference NAS VM using the existing local Jellyfin image (no pull):
```sh
sudo ./probe
```

The script creates two temporary non-networked containers, cap-drop ALL, UID/GID 65534, and disposable tmpfs trees. No real NAS storage, installed container, global profile, or production configuration is modified. The test-specific profile is intentionally permissive except for the tested deny rules and is NOT a production base policy. It is loaded under a unique name, replaced and removed after the disposable containers stop. Normal exit cleans temporary resources; an incomplete cleanup is reported. The control container uses its ordinary profile. If the RW baseline is denied, the experiment stops rather than pretending the restriction worked.

The probe checks path reads, create/overwrite/delete/rename/link denial, unrelated writable state, a separate writer container, a new propagated RW mount and relaxation, including requests from the same existing long-lived process. It reports whether a descriptor opened before restriction remains writable; that result is diagnostic, not silently counted as a universal revocation guarantee. No mmap/metadata/alias/raw-device coverage, no actual USB and no reboot validation yet. Verify the actual installed Podman confinement and source before deriving a dedicated production profile; do not copy this experimental profile into /etc/apparmor.d. The production commands are intentionally not implemented until the mechanism and baseline are established.
