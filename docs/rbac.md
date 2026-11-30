# Role-based access control

Enroute Haye stores one approved role on `users.role`: `SUPER_ADMIN`,
`ADMINISTRATOR`, `CONTENT_MANAGER`, `TRIP_MANAGER`, or `REGISTERED_USER`.
The existing role column is reused; no separate role table or user/password
replacement is introduced. New registrations are always `REGISTERED_USER`,
even if a request includes a different role. Existing unrecognized role values
are migrated to `REGISTERED_USER`; legacy `admin` and `manager` values become
`ADMINISTRATOR` and `TRIP_MANAGER`, respectively. Existing password hashes are
not touched.

## Permission matrix

| Capability | Super Admin | Administrator | Content Manager | Trip Manager | Registered User |
| --- | --- | --- | --- | --- | --- |
| All administrative modules | Yes | No | No | No | No |
| Cross-module dashboard | Yes | Yes | No | No | No |
| Operational administration and user records | Yes | Yes | No | No | No |
| Assign user roles | Yes | No | No | No | No |
| Cultural content and accommodation information | Yes | Yes | Yes | No | No |
| Trips and bookings | Yes | Yes | No | Yes | Own trips only |
| Transport operators, reviews, departments and jobs | Yes | Yes | No | No | No |
| Own profile and trip planning | Yes | Yes | Yes | Yes | Yes |
| Other users' private trips | Yes, in admin trip tools | Yes, in admin trip tools | No | Yes, in admin trip tools | No |

`EnrouteHaye.Authorization` is the policy source. The authenticated LiveView
session invokes it on every administrative LiveView mount and event; unknown
views are denied. `/uploads` and the admin audio manager use this policy gate.
The public `/audio` route remains available for playback, but its upload event
rechecks the actor's current database role before storing a track. Role
assignment also checks the caller in `Accounts.assign_role/3`; regular user
changesets never cast `role`. Saved-trip reads and updates continue to use the
existing account or guest-token ownership query. The administrative trip
context separately requires trip access before reading or updating all-user
trip records.
The cross-module dashboard is limited to Super Admins and Administrators because
it includes user, booking, trip, and content metrics; other managers land on
their permitted trip or cultural-content module instead.

## Migration and initial Super Admin

Run the standard migration in the environment you intend to deploy:

```sh
mix ecto.migrate
```

The migration normalizes existing role values, sets the database default,
requires a role, and adds a check constraint for exactly the five values. It
does not create or promote a Super Admin. Test or production data is not
modified by this implementation task.

Create and confirm an account using the existing registration and email
confirmation flow. Then, from an operator-approved environment and database,
run:

```sh
mix accounts.grant_super_admin confirmed-account@example.com
```

The task requires typing the exact email, only accepts an existing
email-confirmed account, and refuses to run once any Super Admin exists. It
does not create credentials or ship a default administrator account. For later
role changes, a Super Admin can use the role selector in User Management;
self-role changes are rejected.
