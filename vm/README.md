# VM / OVA -- Domain Fall

Guest OS: **Ubuntu Server 24.04 LTS** (official cloud image), via
QEMU/KVM + cloud-init (NoCloud). Native build -- a real Samba AD DC
(`samba-tool domain provision`), no Docker anywhere, matching this
box's own Dockerfile's package list exactly, reusing the same shared
base image and the smbd/nmbd-conflict fix every other AD-DC VM in this
series already established.

Flags are **static**, baked in once at provisioning time from a fixed
release secret (not a per-deployment secret like the Docker build
uses) -- every copy of the exported OVA has the same flags. The
release secret itself is never committed; `organizer/release-secret.txt`
(gitignored) holds it, and `organizer/verify.py` uses it to check
submissions.

This box is the game's own finale: **real AD ACL abuse culminating in
genuine domain takeover**, not literal DCSync (confirmed in a pre-build
spike not to work reliably against a Samba AD DC -- Impacket's own
issue tracker acknowledges its DRSUAPI client was never tested against
non-Windows AD servers, and Samba's own `samba-tool drs` replication
tooling needs much broader join-level rights than a narrowly-granted
domain-NC ACE provides). The actual exploit: a leftover ACE grants a
low-privilege account both `WriteProperty` on Domain Admins' own
`member` attribute and the `Self-Membership` extended right; that
combination lets the account add itself to Domain Admins via a plain
`ldapmodify`. As a genuine Domain Admin, it then resets the real
Administrator account's own password (a standard `unicodePwd` write,
no old password needed) and logs in as Administrator directly.

`verify.sh` drives this exact exploit chain for real -- a genuine
`ldapmodify` self-add using the leftover ACE, then a genuine
`unicodePwd` reset -- not a shortcut around it, confirming along the
way that a plain domain user can't reach the Domain-Admins-gated share
and that a Domain Admin who isn't Administrator specifically still
can't reach the Administrator-only share.

## Layout

```
vm/
    images/            base cloud image (downloaded, gitignored, large)
    cloud-init/        user-data.yaml, meta-data.yaml, network-config.yaml
                       (committed -- this IS the reproducible setup)
    seed/              generated cloud-init seed.img (gitignored)
    disks/             the VM's writable qcow2 disk (gitignored, large)
    keys/              build-only SSH keypair (gitignored -- never shared
                       with players; regenerate your own if rebuilding)
    scripts/
        box.sh                full build in one command (create -> boot
                               -> provision -> verify -> export -> OVA)
        create-disk.sh         build the disk + seed from the base image
        boot-vm.sh             start the VM (host-only networking, 2GB RAM
                               -- a real AD DC needs more than the 1GB
                               default every single-host box uses)
        stop-vm.sh             clean shutdown
        provision.sh           (host) deploy the challenge via SSH
        remote-provision.sh    (runs inside the VM) actual setup logic --
                               a direct translation of this box's own
                               docker/entrypoint.sh, no Docker involved.
                               NOT safely re-runnable against an already-
                               provisioned domain -- rebuild the disk from
                               scratch (create-disk.sh --force) to retry.
        verify.sh               proves all 10 flags work, over SSH, incl.
                               the real ldapmodify self-add + Administrator
                               password reset
        export-vm.sh            snapshot + flatten to a standalone qcow2
        export-ova.sh            package that into a standard OVA
```

## Build from source

```
cd vm
# put ubuntu-24.04-server-cloudimg-amd64.img in images/ first
# put your own ed25519 keypair in keys/ctfbuilder_ed25519[.pub],
# and reference the .pub in cloud-init/user-data.yaml
# generate a release secret: openssl rand -hex 32 > ../organizer/release-secret.txt
./scripts/box.sh
```

Or run the individual steps by hand (same sequence `box.sh` runs):
`create-disk.sh` -> `boot-vm.sh` -> `provision.sh` -> `verify.sh` ->
`export-vm.sh` -> `export-ova.sh`.

Before committing or uploading, run `../scripts/check-flag-leak.sh`
from the repo root to confirm no real flag value ever landed in the
tracked source tree.

## Using the pre-built OVA

Download the `.ova` from this repo's Releases page, then File > Import
Appliance in VirtualBox (or Open in VMware Workstation/Fusion). Power
it on and wait for boot -- a real AD DC takes longer than a simple
single-host box, budget a couple of minutes. Find its IP (depends on
your chosen networking mode) and browse to SMB (445/139), LDAP/LDAPS
(389/636), Kerberos (88), or DNS (53).

**This is an intentionally vulnerable machine. Import it only on an
isolated network.**
