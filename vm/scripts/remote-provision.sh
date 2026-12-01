#!/usr/bin/env bash
# remote-provision.sh — runs INSIDE the guest (invoked by provision.sh
# over SSH as ctfbuilder, with sudo). Native build: a real Samba AD DC
# (samba-tool domain provision) with a real exploitable ACE on Domain
# Admins, no Docker anywhere -- a direct translation of this box's own
# docker/entrypoint.sh (see
# ctf-orchestrator/boxes-src/domainzero-legendary-domainfall/docker/).
# NOT safely re-runnable against an already-provisioned domain --
# rebuild the disk from scratch (create-disk.sh --force) to retry.
#
# Flags are STATIC (release-secret-derived), same convention as every
# other Halcyon-series VM.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"
export CTF_SECRET="$RELEASE_SECRET"

flag() { python3 /tmp/generate_flags.py "$1"; }

REALM="DOMAINZERO.LOCAL"
DOMAIN="DOMAINZERO"
ADMIN_BOOTSTRAP_PASSWORD="Pr0vis10n-Only-2024!"  # provisioning-only, never meant to be found by a player
MIGRATION_USER="m.osei"
MIGRATION_PASSWORD="MOsei-Welcome-2026!"  # fixed/narrative -- derivable from the staff-directory's own stated convention

DECOY_USERS=(j.alvarez p.natarajan m.webb d.kowalski s.okafor t.nguyen l.fischer a.bianchi \
             k.oyelaran b.santos c.wren h.park f.dubois n.ibrahim q.delgado v.sokolov)
DECOY_PASSWORD="NotTheWeakOne#2026"

echo "== Stopping the package's own auto-started standalone smbd/nmbd/winbind =="
# Same real bug fixed building every other AD-DC VM in this series:
# apt's postinst for the samba package auto-starts the classic
# standalone smbd/nmbd, which collides with the real AD DC daemon's
# own embedded smbd on ports 53/445.
sudo systemctl stop smbd nmbd winbind 2>/dev/null || true
sudo systemctl disable smbd nmbd winbind 2>/dev/null || true
sudo systemctl mask smbd nmbd winbind 2>/dev/null || true
sudo pkill -9 -f '/usr/sbin/smbd' 2>/dev/null || true
sudo pkill -9 -f '/usr/sbin/nmbd' 2>/dev/null || true
sudo rm -f /run/samba/smbd.pid /run/samba/nmbd.pid

echo "[*] Provisioning the DOMAINZERO domain..."
sudo rm -f /etc/samba/smb.conf
sudo samba-tool domain provision \
    --use-rfc2307 \
    --realm="${REALM}" \
    --domain="${DOMAIN}" \
    --server-role=dc \
    --dns-backend=SAMBA_INTERNAL \
    --adminpass="${ADMIN_BOOTSTRAP_PASSWORD}" | sudo tee /tmp/provision.log >/dev/null

echo "[*] Creating domain accounts..."
for u in "${DECOY_USERS[@]}"; do
    sudo samba-tool user create "$u" "${DECOY_PASSWORD}" >/dev/null
done
sudo samba-tool user create "${MIGRATION_USER}" "${MIGRATION_PASSWORD}" >/dev/null

echo "[*] Installing samba as a real systemd service (survives reboot) =="
sudo systemctl unmask samba-ad-dc 2>/dev/null || true
sudo systemctl enable samba-ad-dc
sudo systemctl start samba-ad-dc

echo "[*] Waiting for samba to come up (plain LDAP, then LDAPS)..."
for i in $(seq 1 60); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/389" 2>/dev/null; then break; fi
    sleep 1
done
for i in $(seq 1 60); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/636" 2>/dev/null; then break; fi
    sleep 1
done
sleep 3

BASE_DN="DC=domainzero,DC=local"
ldap_set_description() {
    local dn="$1" value="$2"
    cat > /tmp/mod.ldif <<EOF
dn: ${dn}
changetype: modify
replace: description
description: ${value}
EOF
    LDAPTLS_REQCERT=never ldapmodify -x \
        -D "CN=Administrator,CN=Users,${BASE_DN}" -w "${ADMIN_BOOTSTRAP_PASSWORD}" \
        -H ldaps://127.0.0.1 -f /tmp/mod.ldif >/dev/null
}

# Flag 3: m.osei's own description -- proves the guessed convention
# password genuinely authenticates, plus the hint toward the real
# headline bug: this account's own rights on Domain Admins, left over
# from the migration project nobody finished cleaning up.
ldap_set_description "CN=${MIGRATION_USER},CN=Users,${BASE_DN}" \
    "$(flag 3) -- migration ticket MIG-4471 never got closed: this account still has a leftover AD rights grant on Domain Admins from when it was used to script the directory cutover. Nobody's gone back to revoke it."

# Flag 4: Domain Admins' own description -- a second, more technical
# confirmation, readable by any authenticated domain bind (same
# default-ACL convention this game's other AD boxes already use for a
# low-stakes attribute read) BEFORE the group's own ACE is actually
# exploited.
ldap_set_description "CN=Domain Admins,CN=Users,${BASE_DN}" \
    "$(flag 4) -- audit flagged this group's own ACL as non-standard months ago, ticket still open."

echo "== THE headline bug: a real, exploitable ACE on Domain Admins =="
# WriteProperty on the 'member' attribute + the Self-Membership
# extended right, both granted to m.osei. Confirmed via a pre-build
# spike that BOTH are needed on this Samba version -- Self-Membership
# alone was rejected with "insufficient access rights," only the
# combination actually lets an authenticated bind add itself.
MIGRATION_SID=$(sudo samba-tool user show "${MIGRATION_USER}" 2>/dev/null | grep '^objectSid:' | awk '{print $2}')
sudo samba-tool dsacl set --objectdn="CN=Domain Admins,CN=Users,${BASE_DN}" \
    --sddl="(OA;;WP;bf9679c0-0de6-11d0-a285-00aa003049e2;;${MIGRATION_SID})(OA;;SW;ab721a53-1e2f-11d0-9819-00aa0040529b;;${MIGRATION_SID})" \
    >/dev/null 2>&1

echo "== Custom file shares =="
sudo mkdir -p /srv/shares/corp-share /srv/shares/boardroom-restricted /srv/shares/domain-root
sudo cp /tmp/shares/corp-share/welcome.txt /tmp/shares/corp-share/staff-directory.txt /srv/shares/corp-share/

sudo sed -i "s/FLAG1_PLACEHOLDER/$(flag 1)/" /srv/shares/corp-share/welcome.txt
sudo sed -i "s/FLAG2_PLACEHOLDER/$(flag 2)/" /srv/shares/corp-share/staff-directory.txt
sudo chmod -R a+rX /srv/shares/corp-share

# Flags 5-6: a share reachable only once the player is a genuine
# member of Domain Admins (real Samba group membership, same as every
# other AD box's own group-gated share convention).
sudo tee /srv/shares/boardroom-restricted/readme.txt >/dev/null <<EOF
Domain Admins only.

$(flag 5)

Next step once you're actually here: this account's new membership
is genuinely real, not a display artifact -- it can reset ANY
account's password domain-wide, including Administrator's own.
EOF
sudo tee /srv/shares/boardroom-restricted/next-steps.txt >/dev/null <<EOF
$(flag 6)

Reset CN=Administrator,CN=Users,DC=domainzero,DC=local's own
unicodePwd attribute (the standard AD "admin reset" write -- new
password only, no old password needed) and log back in as that
account for the final takeover.
EOF
sudo chmod -R a+rX /srv/shares/boardroom-restricted

# Flags 7-10: gated specifically to the Administrator account's own
# identity (valid users = Administrator), not to any fixed password --
# the player resets Administrator's real password to whatever they
# choose via the ACL-abuse write above, so these just need to
# recognize that account, not a predetermined credential value.
sudo tee /srv/shares/domain-root/takeover-confirmed.txt >/dev/null <<EOF
If you're reading this as Administrator, the reset genuinely worked --
this isn't gated on any password this box shipped with.

$(flag 7)
EOF
sudo tee /srv/shares/domain-root/decommission-notes.txt >/dev/null <<EOF
Case closed: MIG-4471 (the leftover Domain Admins ACE on m.osei) is
the root cause of this entire chain. Every earlier Domain Zero
Directory incident this season traced back to credential hygiene --
this one traced back to an access grant nobody remembered to revoke
once its one-time purpose was done.

$(flag 8)
EOF
sudo tee /srv/shares/domain-root/cleanup-todo.txt >/dev/null <<EOF
Follow-up for next quarter: audit every group's own DACL for
leftover Self-Membership/WriteProperty grants, not just account-level
ACLs. This one hid in plain sight for months.

$(flag 9)
EOF
flag 10 | sudo tee /srv/shares/domain-root/root.txt >/dev/null
sudo chmod -R a+rX /srv/shares/domain-root

sudo tee -a /etc/samba/smb.conf >/dev/null <<EOF

[corp-share]
    path = /srv/shares/corp-share
    guest ok = yes
    browseable = yes
    read only = yes

[boardroom-restricted]
    path = /srv/shares/boardroom-restricted
    guest ok = no
    browseable = no
    read only = yes
    valid users = @"Domain Admins"

[domain-root]
    path = /srv/shares/domain-root
    guest ok = no
    browseable = no
    read only = yes
    valid users = ${DOMAIN}\\Administrator
EOF

sudo smbcontrol all reload-config >/dev/null 2>&1 || true

echo "Done."
