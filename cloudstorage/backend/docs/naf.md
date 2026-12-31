# NAF v4 description

| Viewpoint | Content |
|---|---|
| **C1** Capability taxonomy | Object storage; identity and access management; tenant management; notification; search |
| **S1** Service taxonomy | Storage (`/v1/buckets`), identity (`/v1/auth`, `/v1/me`, `/v1/users`, `/v1/roles`), operation (`/v1/tenants`, `/healthz`), information (`/v1/notifications`, `/v1/search`) |
| **S3** Service interfaces | JSON over HTTP, listed in the [README](../../README.md#api) |
| **L2** Logical scenario | Operator sets up a tenant; its administrator creates users and roles; users and programs store objects |
| **L4** Logical activities | See the request sequence in [uml.md](uml.md#a-request) |
| **L7** Logical data model | See the domain in [uml.md](uml.md#domain) |
| **P1** Resource types | D service (vibe.d), OpenUI5 application, file system volume |
| **P2** Resource structure | One container with the service and the user interface, one persistent volume, TLS termination in front |
| **A1** Standards | HTTP, JSON, PBKDF2-HMAC-SHA256 (RFC 8018), Content Security Policy Level 3 |

## Security measures

- Passwords: PBKDF2-HMAC-SHA256 with 600,000 iterations and a random salt
- Sessions: random 256-bit tokens, stored only as SHA-256 digest; cookie is `HttpOnly`, `Secure` and `SameSite=Strict`
- Sign-in is limited to five attempts in five minutes per account and address
- Permissions are read for every request, so changes apply at once
- Nobody can grant, or manage accounts with, permissions they do not have
- Every tenant keeps at least one active administrator
