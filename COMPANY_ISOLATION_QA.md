# Company-isolated mobile storage (review branch, not a release)

- Company dropdown requests the existing `Company/GetMobileAppCompanies` endpoint
  on login and on Refresh, including when a local directory exists. A successful
  list (even empty) replaces the directory; only a network timeout/connection
  error uses cached company labels, never an explicit policy rejection. Account
  authentication remains server-authoritative.
- Successful login must match the selected CompanyId and JWT subject; verify a
  company claim when available. The current MSAPI token does **not** include
  CompanyId, so server-side signature/tenant enforcement on all endpoints needs
  a separate security review; mobile checks are defense in depth, not API
  authorization. No API schema changes are part of this branch.
- Each authenticated company/user owns its separate SQLite file, cache stamps,
  personal invoice draft, quotation drafts, route-map, profile metadata/files,
  payment details, product/client/stock/receipt/route/history/summary caches, and
  pending orders. Logout closes the session without deleting any partition.
  The app recreates authenticated bloc/repository providers across a login
  boundary; captured session-specific work and Dio refreshes cannot switch to
  another company. Receipt creation remains online-only, as in the original app.
  An old unacknowledged invoice keeps its UUID. Sync only occurs under the
  original company/user/employee/route/vehicle; reassigned routes/vehicle entries
  remain pending for review. The existing API consumes UUID+company for retries.
- Upgrade: original `clients.db` and old preference data remain present, never
  deleted or altered. Exactly once, select the stored *pre-upgrade* authenticated
  owner identity and copy its attributable pending rows (company, employee,
  route, vehicle and UUID all match) with line data in a destination transaction.
  Explicitly company/employee/user/route-tagged legacy cached invoices,
  receipts, clients and routes can move when origin matches; company-wide
  catalogue items are scoped. Attributable invoice and quotation drafts recover once for the recorded prior owner and matching customer/employee/vehicle scope; originals stay archived. Legacy untagged summary caches, image paths,
  stale profile preferences, unverified quote drafts, other or ambiguous rows remain archived and
  are not read/synced as another user's data. Users should refresh derived
  summaries online. The generic upgrade recovery notice does not expose other
  companies' records. Do not uninstall/clear app data. Support can inspect a
  backed-up copy of the old DB/old preferences, reconcile UUIDs against verified
  company records/server, then migrate approved attributable rows via a reviewed
  repair; do not bulk reassign or replay them. No live migration performed here.
- The pre-existing invoice delete API route is misspelled in the baseline and is
  outside this feature's scope; its company payload is corrected and the unused
  fixed-company example removed. Do not enable destructive actions merely as
  part of this rollout.
- QA: use two authorized synthetic companies with the same numeric customer,
  user, route, product and invoice IDs, distinct names and amounts. Upgrade a
  copy of an installed single-company DB containing pending invoices. Verify
  source and archived rows unchanged, recovered UUID/lines, B no access to A,
  A restored after logout/sign-in, no cross-company cache refresh/clear,
  separate users in same company, stale HTTP reply/refresh rejected, and actual
  login UI company selection. Run `flutter test`, `flutter analyze
  --no-fatal-infos --no-fatal-warnings`, `flutter build apk --debug` on Flutter
  3.38.9. Actual deployed MSAPI cross-tenant access, real existing user device
  upgrade, offline/restored network and physical print QA remain release gates.
