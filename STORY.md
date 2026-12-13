# Case File 7: Domain Fall

The Kerberoasted account from Case File 6 is privileged enough to see
what Meridian's own access reviews missed: a leftover ACE on the
Domain Admins group itself, granting this account both the right to
write to the group's membership and the standing self-membership
right that makes writing to it meaningful. Two permissions that were
never supposed to coexist, sitting there since some change nobody
reverted.

One `ldapmodify` adds the account to Domain Admins. From there it's
not an escalation anymore, just paperwork: reset Administrator's own
password directly, no old password required, and log in as
Administrator. Real domain takeover, built from nothing this
engagement hadn't already proven piece by piece.

It's also the moment Odalys stops treating GHOST-0 as background
noise. Whoever left that ACE didn't do it carelessly — they did it the
way you'd do it if you planned on coming back through it. Case File 8
is where that question gets answered.
