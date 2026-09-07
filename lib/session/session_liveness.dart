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
