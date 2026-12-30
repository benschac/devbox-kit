# Security

## Report a vulnerability

[Report privately through GitHub](https://github.com/benschac/devbox-kit/security/advisories/new). Include the affected revision, steps using synthetic data and the expected behavior. Keep credentials, server addresses, private repository names, pairing links and raw deployment logs out of public issues.

## Trust boundaries

- Review changes before running them. Alchemy runs code on the operator's laptop and the bootstrap runs as root on the server. Test pull requests in a disposable environment without credentials or access to your network.
- All projects run as one `devbox` user. A process can read sibling projects, their deploy keys and agent sessions. Separate keys limit each individual GitHub grant. Use separate accounts or hosts for different trust levels.
- Keep production data, administrative tokens, signing keys and real customer data off the development host. Keep local project registrations and Alchemy logs outside version control. Avoid shell tracing when entering credentials.
- Verify SSH fingerprints independently. Restrict both IPv4 and IPv6 ingress. Use private access controls for development services and keep Tailscale Funnel off. A hostname or pairing link alone does not restrict network access.
- If a host is compromised, isolate it, revoke deploy keys and agent sessions, remove the device from your tailnet and rebuild from trusted sources. Rotate any credentials available to that user.
