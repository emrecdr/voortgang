import 'token_info.dart';

/// Combining the two independent ways of knowing the session is finished.
///
/// A dead session announces itself twice, and neither announcement is
/// sufficient alone:
///
///   * **A 401 during a sync.** An observed fact, and the only one available
///     when the stored token looks fine but the server disagrees. It requires
///     a sync to have been attempted, so it is absent on a cold launch.
///   * **The stored token's own `exp` having passed.** Available before any
///     request, costs nothing, and survives a restart — which is exactly the
///     case the 401 cannot cover.
///
/// Either one means the same thing to a parent, so the banner is the same for
/// both. That is why this is an `||` and not an `&&`.
///
/// **This exists as a named function because the `||` was load-bearing and
/// untested.** It lived inline in the composition root, where nothing could
/// reach it: `_HomePageState` builds its own [SessionStore] and
/// `http.Client`, so there is no seam a widget test can drive without
/// standing up real secure storage and real HTTP. Changing the operator to
/// `&&` left all 1257 tests green.
///
/// The failure that hides behind is silent and user-facing. With `&&`, a cold
/// launch has no report, `sawExpiredResponse` is null, and the whole
/// expression collapses to false no matter how long the token has been dead —
/// so a parent returning after a week gets an empty dashboard and no reason
/// for it. `header.dart` names that exact outcome as the thing the flag
/// exists to prevent: showing the emptiness without the reason sends them
/// looking for a child who had done nothing.
///
/// [sawExpiredResponse] is null when no sync has run yet, which is the cold
/// launch this whole function is about. It is deliberately *not* defaulted to
/// false at the call site — the null is the interesting input, and collapsing
/// it before it arrives here would put the untested part back where it was.
bool sessionIsUnusable({
  required bool? sawExpiredResponse,
  required bool storedTokenExpired,
}) => (sawExpiredResponse ?? false) || storedTokenExpired;

/// Whether [token] is one this app already knows StudyGo will refuse — so
/// that finding it in the login page's cookie jar is not a sign-in.
///
/// **The jar outlives the token in it.** The WebView keeps its cookies
/// between launches, and the login page captured on its first page load if
/// the jar held an auth cookie at all. So after a 401, pressing *Sign in*
/// could find the refused token still sitting there and "capture" it at
/// once: reported as success, nothing renewed, the expired strip back on the
/// dashboard. Whether StudyGo's page clears a dead cookie on load was never
/// measured, and this makes the answer not matter.
///
/// The same two ways of knowing as [sessionIsUnusable], applied to a
/// candidate rather than to the session already held: the exact token a
/// sync saw refused ([refusedToken], null when none was), or one whose own
/// `exp` has passed. A token that cannot be read is *not* dead — unknown is
/// not expired, the rule `TokenInfo` keeps — so an opaque token nobody
/// refused is still somebody's sign-in.
///
/// Deliberately not "clear the jar", which is H6 and a household decision:
/// this discards nothing, it only declines to call the old token new.
bool isKnownDeadToken(
  String? token, {
  required String? refusedToken,
  required DateTime now,
}) =>
    token != null &&
    (token == refusedToken || TokenInfo.parse(token).isExpiredAt(now));

/// How long before a sign-in runs out the app starts saying so.
///
/// Three days, as `edcb8f0` designed it: long enough to find a quiet evening
/// to sign in again, short enough that a session lasting about ten days is
/// not announced for a third of its life.
const Duration signInWarningWindow = Duration(days: 3);

/// Calendar days until the sign-in in [token] runs out — 0 for today, 1 for
/// tomorrow — when that is within [signInWarningWindow], or null.
///
/// **Designed on 2026-08-25 and never shown.** `edcb8f0` gave the app a way
/// to "warn days ahead rather than meeting expiry as a failed sync", and no
/// screen used it; it went as dead code in the 2026-09-10 simplify pass. Since
/// Nestwatch deferred its own check (#669), meeting expiry as a failed sync is
/// an evening the child is held at the allowance.
///
/// Null for a sign-in already run out — the expired strip says that, in its
/// own words — and for a token with no readable expiry, since unknown is not
/// expiring.
///
/// **Calendar days, counted on dates rather than durations.** Four hours
/// away past midnight is "tomorrow", not "today"; and the difference is taken
/// between UTC dates built from the local ones, because subtracting local
/// midnights loses a day across the spring clock change: 29 March 2026 is 23
/// hours long in Amsterdam, so two local midnights apart is 47 hours, which
/// `inDays` floors to one.
int? daysUntilSignInRunsOut(String? token, DateTime now) {
  final expires = TokenInfo.parse(token).expiresAt;
  if (expires == null) return null;
  final remaining = expires.difference(now.toUtc());
  if (remaining.isNegative || remaining > signInWarningWindow) return null;
  final today = now.toLocal();
  final day = expires.toLocal();
  return DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
}

