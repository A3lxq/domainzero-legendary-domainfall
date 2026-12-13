# Domain Zero Directory -- Domain Fall

![banner](banner.jpeg)

**Difficulty: Legendary tier.** The seventh box of **Domain Zero
Directory**, a new 8-tier red-team game -- a separate ladder from
[The Halcyon Protocol](https://github.com/A3lxq?tab=repositories&q=synnefo-)
series, synthesizing the whole game's arc into one final engagement
against the real Samba AD DC.

This box: real AD ACL abuse culminating in genuine domain takeover --
**not** literal DCSync. A leftover ACE grants a low-privilege account
both `WriteProperty` on Domain Admins' own `member` attribute and the
`Self-Membership` extended right; that combination lets the account
add itself to Domain Admins via a plain `ldapmodify`. As a genuine
Domain Admin, it then resets the real Administrator account's own
password (a standard `unicodePwd` write, no old password needed) and
logs in as Administrator directly. Real, complete domain takeover,
built entirely from mechanics already proven elsewhere in this game.
10 real flags, no decoys.

A real finding from building this box: DCSync is **not** reliably
achievable against a Samba AD DC. Impacket's own issue tracker
confirms its DRSUAPI client code was never tested against non-Windows
AD servers -- a maintainer-acknowledged, unfixed interop gap. Samba's
own `samba-tool drs` replication tooling was tried as an alternative
and also rejected, since it needs much broader join-level rights
(schema + configuration naming-context access) than a narrowly-granted
domain-NC ACE provides. The ACL-abuse mechanic above is the real,
verified alternative.

> "GHOST-0 was never closed. Whoever opened that ticket thought it was
> one account. It wasn't." — see [`STORY.md`](STORY.md) for the full
> case file.

## Running it

This box is built and provisioned per-team by
[ctf-orchestrator](https://github.com/A3lxq/CTF-orchestrator) (Docker
or Kubernetes backend) -- this repo holds the box's own source
(`docker/Dockerfile`, `docker/entrypoint.sh`, the per-team
`CTF_SECRET`/HMAC flag scheme) which the orchestrator pulls in as a
git submodule under its own
`boxes-src/domainzero-legendary-domainfall/`.

To build and run it standalone for testing:
```bash
cd docker
docker build -t ctf-boxes/domainzero-legendary-domainfall:latest .
docker run -d --cap-add SYS_ADMIN --cap-add NET_ADMIN \
    -e CTF_SECRET=<any-string> \
    -p 445:445 -p 139:139 -p 389:389 -p 636:636 -p 88:88 \
    -p 464:464 -p 53:53 -p 135:135 -p 3268:3268 -p 3269:3269 \
    ctf-boxes/domainzero-legendary-domainfall:latest
```

Note the required `--cap-add SYS_ADMIN --cap-add NET_ADMIN` -- a plain
`docker run` without these will fail during the AD domain provision
step.

## More

- [`STORY.md`](STORY.md) — the in-universe case file
