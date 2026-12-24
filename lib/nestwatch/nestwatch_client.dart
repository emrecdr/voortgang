import 'dart:convert';
import 'dart:io';

import 'pinned_client.dart';

/// The one capability [PracticePush] needs from a Nestwatch: push a grant.
///
/// An interface rather than the concrete [NestwatchClient] so the push
/// orchestrator can be tested against a fake that records calls, without a
/// socket. [NestwatchClient] is the production implementation.
abstract interface class GrantSink {
  /// Pushes a grant, reporting [progress] — today's work — when there is any.
  ///
  /// Null [progress] is the original contract, a bare "this was earned", and
  /// is what yesterday's catch-up sends: today's counts would lift today's
  /// gate with last night's work. See [NestwatchClient.grantBody].
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  });

  /// Today's usage as this integration may see it, for confirming a grant
  /// actually landed — or null when it could not be read.
  ///
  /// Part of this interface rather than only of the concrete client because a
  /// grant is not believed until it is read back — see [PracticePush].
  Future<UsageToday?> usageToday();
}

/// The two things the pairing screen needs from a Nestwatch: redeem a link,
/// and say what that link is worth.
///
/// An interface for the same reason [GrantSink] is one — [NestwatchClient] is
/// `final`, so a widget test cannot fake it, and the decision worth testing
/// here is a refusal that must happen *before* a credential is stored. Kept
/// apart from [GrantSink] rather than merged into it: the push has no business
/// redeeming links, and the pairing screen has none granting time.
abstract interface class PairingSink {
  /// Redeems a one-use pairing token, returning the session cookie or null.
  Future<String?> redeemPairing(String token);

  /// What the session just established is allowed to do.
  Future<PairingScope> sessionScope({required String expecting});
}

/// A small, pinned client for the one Nestwatch this household paired with.
///
/// It speaks exactly four requests: redeem a pairing token, ask what that
/// pairing is allowed to do, push a grant, read today's usage back. That
/// narrowness is deliberate — Voortgang has no business driving screenshots or
/// shutdowns, and a client that cannot express those cannot be repurposed to.
/// The full dashboard client already exists in `nestwatch-mobile`; this is not
/// a second copy of it, it is the sliver this app needs.
///
/// **The fourth request does not widen that.** `GET /session` reports what the
/// caller already holds; it cannot change anything, and asking it is how this
/// app finds out it was handed a credential *wider* than the sliver above.
///
/// Every call goes through [pinnedHttpClient], so the certificate is verified
/// against [fingerprint] during the handshake, before any cookie is sent.
final class NestwatchClient implements GrantSink, PairingSink {
  /// `host:port`.
  final String authority;

  /// The pinned certificate digest (32 raw bytes).
  final List<int> fingerprint;

  /// The session cookie header value to replay, or null before pairing.
  final String? sessionCookie;

  /// How long one exchange may take before it is abandoned.
  ///
  /// Far tighter than the StudyGo client's bound, because the far end is on
  /// the same LAN: a healthy answer arrives in milliseconds, so five seconds
  /// is already three orders of magnitude of headroom.
  ///
  /// The fault it exists for is a PC that is *asleep rather than off*. An off
  /// machine refuses the connection and fails immediately; a sleeping one can
  /// accept and then never speak, and every push here runs inside the same
  /// try block as a StudyGo sync — so without this, a sleeping Nestwatch
  /// hangs a sync that had nothing to do with it.
  final Duration timeout;

  const NestwatchClient({
    required this.authority,
    required this.fingerprint,
    this.sessionCookie,
    this.timeout = const Duration(seconds: 5),
  });

  Uri _url(String path) => Uri.parse('https://$authority$path');

  /// Runs one pinned exchange under [timeout], closing the client after.
  ///
  /// **One place rather than four.** Every request below needs the same
  /// pinned client, the same bound and the same `close(force: true)`, and
  /// four copies of that is four chances to omit the bound — which is how the
  /// hang this fixes would come back. A fifth request cannot forget it,
  /// because the only way to get a client here is through this method.
  Future<T> _exchange<T>(Future<T> Function(HttpClient) send) async {
    var mismatch = false;
    final client = pinnedHttpClient(fingerprint,
        connectTimeout: timeout, onMismatch: () => mismatch = true);
    try {
      return await send(client).timeout(timeout);
    } catch (_) {
      if (mismatch) throw const CertificateMismatch();
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  /// Redeems a one-use pairing token and returns the session cookie the
  /// server set, or null if the token was refused.
  ///
  /// `GET /p/{token}` redirects (303) whether or not the token was valid —
  /// Nestwatch does that on purpose, so a guesser cannot tell a live pairing
  /// from a dead one. So "did it work" is not the status code.
  ///
  /// **It is whether a cookie came back, and that was checked rather than
  /// assumed** (2026-09-02, against a live server): a replayed token and an
  /// invented one both redirect and both return *no* cookie, because the
  /// session is only written on the success path. An earlier version of this
  /// comment told the caller to confirm with a real read; no caller did, and
  /// the confirmation turns out to be unnecessary rather than missing.
  @override
  Future<String?> redeemPairing(String token) => _exchange((client) async {
        final request = await client.getUrl(_url('/p/$token'));
        request.followRedirects = false;
        final response = await request.close();
        await response.drain<void>();
        return _sessionCookieFrom(response);
      });

  /// Pushes an earned grant of [minutes] with the given [source] and returns
  /// the server's decision.
  ///
  /// [idempotencyKey] lets a retry whose response was lost receive the
  /// original outcome instead of granting again; pass a fresh UUID per logical
  /// grant and reuse it across that grant's retries.
  @override
  Future<GrantOutcome> grant({
    required int minutes,
    required String source,
    required String idempotencyKey,
    ReportedProgress? progress,
  }) =>
      _exchange((client) async {
        final request = await client.postUrl(_url('/api/extra-time'));
        _authorise(request);
        request.headers.contentType = ContentType.json;
        request.headers.set('Idempotency-Key', idempotencyKey);
        request.write(
            grantBody(minutes: minutes, source: source, progress: progress));
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        return GrantOutcome.fromResponse(response.statusCode, body);
      });

  /// Today's usage as this integration sees it, for reading a grant back
  /// after pushing it.
  ///
  /// The read-back-what-you-wrote confirmation: a grant that returned `ok`
  /// but did not land is a lie worth catching, and this is how the caller
  /// catches it — in `extra_mins` for an ungated provider, and in the gate's
  /// own ledger for a gated one, since a gated grant never moves `extra_mins`.
  @override
  Future<UsageToday?> usageToday() => _exchange((client) async {
        final request = await client.getUrl(_url('/api/usage/today'));
        _authorise(request);
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        return UsageToday.fromResponse(response.statusCode, body);
      });

  /// The body of one grant push — pure, so the exact bytes can be pinned
  /// against what Nestwatch was captured accepting (`nestwatch_contract_test`).
  ///
  /// **Why it is pinned at all.** Until 2026-09-29 this app's push was
  /// `{"minutes": 0, "source": "studygo"}` and it was believed, here and in a
  /// message to nestwatch, to carry the child's count. It did not; the count
  /// only decided *whether* to push. A gate lifts on counts, so for as long as
  /// a household had one, practice could never open it — and nothing in
  /// either repository pinned what this client actually wrote.
  ///
  /// [minutes] stays, always 0 from [PracticePush]: ignored for a provider
  /// source, but required by nestwatch builds before `de7083a`, and zero is
  /// what makes the security property legible in a capture.
  static String grantBody({
    required int minutes,
    required String source,
    ReportedProgress? progress,
  }) =>
      jsonEncode({
        'minutes': minutes,
        'source': source,
        if (progress != null)
          'progress': {
            'questions': progress.questions,
            'minutes': progress.minutes,
          },
      });

  /// What the paired session is allowed to do, as the server reports it.
  ///
  /// **Why this app asks.** Nestwatch mints two kinds of pairing link and they
  /// are byte-identical in form — the scope lives in `pairing.json` on the PC,
  /// never in the link — so a parent who runs the shorter command and pastes
  /// the result here gets an app that works perfectly while holding the whole
  /// parent dashboard's authority. Naming the right command in the pairing
  /// screen is prevention; this is the only detection available.
  ///
  /// **It is not behind `require_auth`.** `/session` sits on nestwatch's outer
  /// router, so it needs no entry in the integration allowlist that governs
  /// `/api/*` — checked against `src/server.rs` and against their own test at
  /// `1129be0`, after this repository asserted the opposite from reading the
  /// allowlist alone. Reading a route list correctly says nothing about which
  /// routes the middleware is mounted on.
  ///
  /// [expecting] is the source name this app pushes under. Passed in rather
  /// than hardcoded so that "is this ours" is decided against the same
  /// constant the push uses, and so this file holds no second copy of the
  /// app's identity.
  @override
  Future<PairingScope> sessionScope({required String expecting}) =>
      _exchange((client) async {
        final request = await client.getUrl(_url('/session'));
        _authorise(request);
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        return pairingScopeFrom(response.statusCode, body,
            expecting: expecting);
      });

  /// Reads one `GET /session` response.
  ///
  /// Pure, and the single place the two scope fields are combined. Nestwatch
  /// warned that checking `kind` alone is a fix that looks complete: a link
  /// minted for a *different* integration is also `kind: "integration"`, and
  /// would push happily under that other name with no error anywhere. So the
  /// name must match too, and a caller must not be able to check one without
  /// the other — the same reason [GrantOutcome.kind] exists.
  static PairingScope pairingScopeFrom(
    int status,
    String body, {
    required String expecting,
  }) {
    if (status != HttpStatus.ok) return const PairingScope(PairingScopeKind.unknown);
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return const PairingScope(PairingScopeKind.unknown);
    }
    if (decoded is! Map<String, dynamic>) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    // A session the server no longer knows. Says nothing about the link that
    // made it — only that pushing under it will now fail.
    if (decoded['authenticated'] != true) {
      return const PairingScope(PairingScopeKind.needsPairing);
    }
    // **Absent and null mean different things, and nestwatch made them
    // different on purpose** (`src/auth.rs`, the `scope` note): a missing key
    // is a build from before scopes existed, which cannot answer the question;
    // a present null is a *session* from before them, which must be remade.
    // Collapsing the two would either nag every household on an older
    // nestwatch, or quietly skip the one session that genuinely needs redoing.
    if (!decoded.containsKey('scope')) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    final scope = decoded['scope'];
    if (scope == null) return const PairingScope(PairingScopeKind.needsPairing);
    if (scope is! Map<String, dynamic>) {
      return const PairingScope(PairingScopeKind.unknown);
    }
    final source = scope['source'];
    if (scope['kind'] == 'integration' && source == expecting) {
      return PairingScope(
        PairingScopeKind.ours,
        source: source as String,
        provider: _providerFrom(decoded),
      );
    }
    // Everything else the server can name: the dashboard link, or an
    // integration link belonging to some other app. Both are real answers and
    // both are wrong for this app, which is why they share a case.
    return PairingScope(
      PairingScopeKind.foreign,
      source: source is String ? source : null,
    );
  }

  /// What the PC says about the integration this session belongs to.
  ///
  /// **Three states, and the middle one is the reason this is not a bool.**
  /// Nestwatch sends `provider` only for an integration scope, so:
  ///
  ///     absent  a nestwatch older than the field, or a scope it does not
  ///             apply to — nothing was asked and nothing is known
  ///     null    asked, and this PC has no such integration installed
  ///     object  installed; `enabled` says whether it will actually grant
  ///
  /// Absent and null are the same falsy value in Dart and mean different
  /// things to a parent — "I cannot tell you" against "there is nothing there".
  /// Same distinction `scope` already needed, same `containsKey` answer, and
  /// nestwatch pointed at this file's own reasoning when they shipped it.
  static ProviderState _providerFrom(Map<String, dynamic> decoded) {
    if (!decoded.containsKey('provider')) return const ProviderUnstated();
    final provider = decoded['provider'];
    if (provider == null) return const ProviderAbsent();
    if (provider is! Map<String, dynamic>) return const ProviderUnstated();
    final minutes = provider['minutes'];
    return ProviderInstalled(
      // Anything other than an explicit `true` is treated as off. A field this
      // app cannot read must not be optimistically assumed to mean "will
      // grant" — the cost of being wrong that way is a child told the rule is
      // live when nothing lands.
      enabled: provider['enabled'] == true,
      minutes: minutes is int ? minutes : null,
    );
  }

  void _authorise(HttpClientRequest request) {
    final cookie = sessionCookie;
    if (cookie != null) request.headers.set(HttpHeaders.cookieHeader, cookie);
  }

  /// Extracts a `name=value` cookie pair from a response's `set-cookie`,
  /// ready to replay as a `cookie` request header.
  static String? _sessionCookieFrom(HttpClientResponse response) {
    final cookies = response.cookies;
    if (cookies.isEmpty) return null;
    final cookie = cookies.first;
    return '${cookie.name}=${cookie.value}';
  }
}

/// What the server did with a pushed grant.
final class GrantOutcome {
  /// Whether minutes were added by this call.
  final bool granted;

  /// Why the server granted nothing, as it said it, or null when it gave no
  /// reason. One field because the wire has one: the three reasons this app
  /// knows are exclusive by construction, and [kind] is where each is placed.
  final String? reason;

  /// Minutes the server actually added, as *it* reported them, or null when
  /// nothing was granted or the response carried no figure.
  ///
  /// Nullable rather than zero-for-none, for the reason `metric_types.dart`
  /// gives about accuracy: zero is a measurement, and "the server did not say"
  /// is not one. A caller that wants to print a number must decide what to do
  /// when there isn't one.
  final int? minutes;

  final int status;

  const GrantOutcome._({
    required this.granted,
    this.reason,
    this.minutes,
    required this.status,
  });

  /// A grant that reached the server and was applied, worth [minutes].
  const GrantOutcome.granted_({this.minutes})
      : granted = true,
        reason = null,
        status = 200;

  /// A grant the server declined because this source already granted today.
  const GrantOutcome.alreadyToday()
      : granted = false,
        reason = _alreadyGrantedToday,
        minutes = null,
        status = 200;

  // The reasons Nestwatch sends with `200 {"ok": false}`.
  static const _alreadyGrantedToday = 'already_granted_today';
  static const _belowThreshold = 'below_threshold';
  static const _dailyCapReached = 'daily_cap_reached';

  /// Whether the server declined because this source already granted today —
  /// a success from the parent's point of view, not an error.
  bool get alreadyGrantedToday => reason == _alreadyGrantedToday;

  /// Reads one `POST /api/extra-time` response.
  ///
  /// Separate from the request so the wire format can be pinned against bodies
  /// captured from a real server — see `nestwatch_contract_test.dart`. Every
  /// field Voortgang depends on is read here and nowhere else, which is the
  /// only reason that list can be stated exactly.
  ///
  /// A body that is not the JSON object expected yields a refusal rather than
  /// throwing: an unparseable answer is one this app cannot act on, and a
  /// screen-time convenience must not become an exception on the dashboard.
  factory GrantOutcome.fromResponse(int status, String body) {
    if (status != HttpStatus.ok) {
      return GrantOutcome._(granted: false, status: status);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return GrantOutcome._(granted: false, status: 0);
    }
    if (decoded is! Map<String, dynamic>) {
      return GrantOutcome._(granted: false, status: 0);
    }
    final granted = decoded['minutes'];
    final reason = decoded['reason'];
    return GrantOutcome._(
      granted: decoded['ok'] == true,
      reason: reason is String ? reason : null,
      // **The server's number, not ours.** Nestwatch reads the reward from the
      // provider's own configuration, so what this app proposed is not what
      // was granted — reporting a local guess would put a figure on screen
      // that nothing measured.
      minutes: granted is int ? granted : null,
      status: status,
    );
  }

  /// A grant Nestwatch answered and refused — the integration is not
  /// installed there, or is switched off.
  const GrantOutcome.refused()
      : granted = false,
        reason = null,
        minutes = null,
        status = 400;

  /// Whether the push reached a server that understood it, whatever it
  /// decided. False means the network or the pin failed and the caller should
  /// keep today's granted-on day unset so a later sync retries.
  bool get reached => status == HttpStatus.ok;

  /// Whether Nestwatch answered and *refused* — as opposed to never answering.
  ///
  /// The two 4xx answers a provider push can get both mean one thing to a
  /// parent: the integration is not switched on over there. Nestwatch spells
  /// them differently ("no 'studygo' integration is installed" and "the
  /// 'studygo' integration is turned off"), and this deliberately does not
  /// read either string — the remedy is the same, and matching on prose would
  /// break the moment that prose is reworded or translated.
  ///
  /// Kept apart from [reached] because collapsing them is what hid this: a
  /// refusal counted as unreachable, so a household that had paired the phone
  /// but never added the integration got silence forever instead of the one
  /// sentence that would have fixed it.
  /// Narrow deliberately. This was `400..499` while `400` was the only 4xx
  /// this endpoint could produce, and nestwatch `8d5f5c3` added another with
  /// an entirely different remedy — a scoped pairing means a session that
  /// predates it now fails closed with `401`. Under the old test every
  /// household that upgraded would have been told to switch on an integration
  /// that was already on, and never told to re-pair.
  bool get refused => status == HttpStatus.badRequest;

  /// The *pairing* was rejected rather than the grant: the session is unknown,
  /// expired, or carries no scope.
  ///
  /// `403` joins `401` because both mean "this credential cannot do this", and
  /// re-pairing is the answer to the one a household can actually hit. A
  /// correct client never sees `403` — it is what nestwatch returns when an
  /// integration reaches outside its allowlist, and the route enumeration in
  /// `nestwatch_contract_test.dart` is what keeps this app inside it.
  bool get pairingRejected =>
      status == HttpStatus.unauthorized || status == HttpStatus.forbidden;

  /// What happened, as one value the caller cannot combine wrongly.
  ///
  /// **Why this exists.** The booleans above look independent and are not, and
  /// deciding from them by hand has now produced the same bug twice: a refusal
  /// read as unreachable (`ff66cbd`, the paragraph above), then a `200` that
  /// was not a grant read as the day latch (`1e4d1a5`). Both times the caller
  /// combined two flags and missed a case; both times the fix was to correct
  /// the combination, which left the next caller free to get it wrong again.
  ///
  /// Switching on this instead makes the analyzer refuse a `switch` that does
  /// not cover every case, so a sixth outcome is a compile error rather than a
  /// silently mislabelled push. The contract test pins [granted] and
  /// [alreadyGrantedToday] against captured bodies, which is a different job.
  GrantOutcomeKind get kind {
    if (refused) return GrantOutcomeKind.refused;
    if (pairingRejected) return GrantOutcomeKind.pairingRejected;
    // Everything else non-200 — a 5xx, a 429, a proxy — is retried in silence.
    if (!reached) return GrantOutcomeKind.unreached;
    // Deliberately requires each case to *exclude* the other rather than
    // testing them in an order that resolves a contradiction silently. A body
    // claiming both `ok: true` and `already_granted_today` is not something
    // Nestwatch sends, and if one ever arrives it is an answer this app cannot
    // place — not a grant to announce because the check happened to run first.
    //
    // The refusals are read the same way: a reason this app knows, and not
    // also a grant. Nestwatch sends each as `200 {"ok": false, "reason": …}`.
    // A reason it does not know is no refusal it can place, so a grant that
    // carries one is still a grant and a refusal that carries one is not
    // understood — as when each reason was its own flag.
    final refusal = switch (reason) {
      _alreadyGrantedToday => GrantOutcomeKind.alreadyGrantedToday,
      _belowThreshold => GrantOutcomeKind.belowThreshold,
      _dailyCapReached => GrantOutcomeKind.dailyCapReached,
      _ => null,
    };
    if (granted && refusal == null) return GrantOutcomeKind.granted;
    if (!granted && refusal != null) return refusal;
    return GrantOutcomeKind.notUnderstood;
  }
}

/// The things a push can turn out to be, exactly one of which is true.
///
/// Distinct from `PushResult`, which is the *decision* this app takes and
/// includes cases that never reach the wire, such as practice under the bar.
enum GrantOutcomeKind {
  /// Minutes were added.
  granted,

  /// The server had already granted for this source today.
  alreadyGrantedToday,

  /// The reported work met no rung yet: try again on the next push.
  belowThreshold,

  /// This source has been paid all today allows.
  dailyCapReached,

  /// The server answered and refused: the integration is absent or off.
  refused,

  /// The pairing itself was rejected — link the phone again.
  pairingRejected,

  /// Nothing understandable came back — network, pin, or a 5xx.
  unreached,

  /// A `200` this app cannot place: neither a grant nor the day latch.
  notUnderstood,
}

/// What one Nestwatch pairing is allowed to do, as `GET /session` reports it.
final class PairingScope {
  final PairingScopeKind kind;

  /// The integration name the server attributes this session to, when it named
  /// one. Null for the dashboard scope and whenever nothing was reported.
  ///
  /// Carried so a wrong link can be described rather than only refused — "this
  /// link belongs to another app" is a different sentence from "this is the
  /// dashboard link", and a parent can act on the difference.
  final String? source;

  /// What the PC reports about the integration behind this session.
  ///
  /// Defaults to [ProviderUnstated], which is what every scope other than
  /// `ours` gets and what an older Nestwatch gets. Nothing changes until the
  /// server actually sends the field.
  final ProviderState provider;

  const PairingScope(
    this.kind, {
    this.source,
    this.provider = const ProviderUnstated(),
  });

  /// Whether a pairing carrying this scope may be kept.
  ///
  /// **Only [PairingScopeKind.foreign] is refused, and the asymmetry is the
  /// point.** `unknown` stores: an older Nestwatch has no scope to report and
  /// an unreachable one has not declined, so refusing it would leave a
  /// household whose link is perfectly good unable to pair because a
  /// verification step could not run. Fail open on the check; fail closed only
  /// on an answer.
  ///
  /// Named here rather than written as a comparison at the call site because
  /// the tempting edit — "refuse `unknown` too, it is safer" — is wrong in a
  /// way that is invisible from the call site, and it breaks the one case
  /// nobody testing on a current build would hit.
  bool get mayBeStored => kind != PairingScopeKind.foreign;

  /// Whether this is something the parent has to go and fix.
  ///
  /// **[PairingScopeKind.unknown] is not, and that is the whole point of
  /// having this separate from "is it verified".** A Nestwatch PC that is
  /// switched off is the ordinary evening state of a household, and so is a
  /// phone that has left the LAN — both are `unreached`. Marking those as a
  /// fault would put a warning in front of a parent almost every time they
  /// opened the screen, which is how a warning stops being read. The two that
  /// remain are the two that will not fix themselves: a link the PC no longer
  /// accepts, and a link that was never this app's.
  ///
  /// A `switch` rather than a comparison so a fifth scope has to decide which
  /// side it is on, instead of defaulting to "not urgent" by omission.
  ///
  /// **`ours` is no longer automatically fine.** A link can be exactly the
  /// right kind and still grant nothing, because the integration behind it is
  /// switched off or was never installed on that PC. Until this asked, the
  /// screen said "checked: this link may only add PC time" over a session
  /// whose every grant would be refused, and the only way to find out was for
  /// a child to clear the bar and receive nothing.
  ///
  /// [ProviderState.canGrant] answers true for both states that do not know,
  /// so a household on an older Nestwatch sees exactly what it saw before.
  bool get needsAttention => switch (kind) {
        PairingScopeKind.ours => !provider.canGrant,
        PairingScopeKind.unknown || PairingScopeKind.unreached => false,
        PairingScopeKind.foreign => true,
        PairingScopeKind.needsPairing => true,
      };
}

/// What the paired PC says about the integration behind a session.
///
/// Sealed rather than a nullable pair, because the three states are not
/// degrees of the same thing and the app does something different in each.
/// A `switch` over this has to name all three, which is the same reason
/// `PushResult` is switched over exhaustively.
sealed class ProviderState {
  const ProviderState();

  /// Whether a grant pushed under this session can actually land.
  ///
  /// False only for an integration the PC has, and has switched off. The two
  /// unknowing states answer true: this app must not tell a parent that
  /// nothing will land when all it really knows is that it was not told.
  bool get canGrant => switch (this) {
        ProviderInstalled(:final enabled) => enabled,
        ProviderAbsent() => false,
        ProviderUnstated() => true,
      };
}

/// The server said nothing about a provider.
///
/// An older Nestwatch, or a scope the field does not apply to. Not an answer,
/// and must not be rendered as one.
final class ProviderUnstated extends ProviderState {
  const ProviderUnstated();
}

/// Asked, and this PC has no such integration installed.
///
/// A real answer with a real remedy — add it on the PC — and distinct from
/// [ProviderUnstated] for exactly that reason.
final class ProviderAbsent extends ProviderState {
  const ProviderAbsent();
}

/// The integration is installed on the PC.
final class ProviderInstalled extends ProviderState {
  /// Whether it will grant. False means every push is refused until somebody
  /// switches it on, while the link itself stays perfectly good — which is why
  /// this is separate from every [PairingScopeKind].
  final bool enabled;

  /// Minutes the PC adds when the bar is cleared, as *it* has them configured.
  ///
  /// Null when the server did not say. Never this app's number: the reward
  /// lives in nestwatch's registry, and stating it here is quoting the rule
  /// rather than predicting tonight.
  final int? minutes;

  const ProviderInstalled({required this.enabled, this.minutes});
}

/// The things a pairing can turn out to be, exactly one of which is true.
enum PairingScopeKind {
  /// An integration scope naming this app's own source. The only one worth
  /// storing.
  ours,

  /// A real scope that is not this app's: the parent dashboard link, or a link
  /// minted for a different integration.
  ///
  /// **The one this check exists for.** Storing it would work — and would give
  /// this app every capability the parent has on that PC.
  foreign,

  /// The server does not recognise this session, or it predates scopes.
  /// Either way the remedy is the same: link the phone again.
  needsPairing,

  /// Nothing answered: the PC is off, this device is not at home, or the PC's
  /// address has changed. No more of a failure than [unknown].
  unreached,

  /// The server did not say: it is a build from before scopes, or it answered
  /// something this app cannot place.
  ///
  /// Never treated as a failure. A household whose link is fine must not be
  /// unable to pair because a verification step could not run.
  unknown,
}

/// What the child did today, as one push reports it: honest questions and the
/// capped minutes of the same attempts. See `EarnedProgress`.
///
/// **Facts, not a verdict** — nestwatch's phrase. Nestwatch judges the rungs
/// and the gate's bar from these; a push that carries none is worth only the
/// provider's single reward and can never lift a gate.
final class ReportedProgress {
  const ReportedProgress({required this.questions, required this.minutes});

  /// Questions from attempts whose pace clears the floor.
  final int questions;

  /// Minutes *practised* in those attempts, each capped — deliberately not a
  /// reward; the two are one transposition apart.
  final int minutes;
}

/// `GET /api/usage/today` as an integration receives it.
final class UsageToday {
  const UsageToday({required this.extraMinutes, required this.gate});

  /// The parent's pool of extra minutes — where an ungated grant lands.
  final int? extraMinutes;

  /// This provider's own gate, or null when it has none. Nestwatch sends the
  /// key whenever there is a gate, lifted or not, so its absence means *no
  /// gate* rather than *nothing yet*.
  final GateReadBack? gate;

  /// Reads one response, or null when it answers nothing this app can use —
  /// a non-200, a body that is not an object, or a `gate` it cannot read.
  ///
  /// **A gate that cannot be read voids the whole read-back** rather than
  /// being read as "no gate": that would confirm a gated grant against
  /// `extra_mins`, which a gated grant never moves — the exact misreading
  /// that told a parent a paid grant had failed.
  static UsageToday? fromResponse(int status, String body) {
    if (status != HttpStatus.ok) return null;
    final Object? decoded;
    try {
      decoded = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final extra = decoded['extra_mins'];
    GateReadBack? gate;
    if (decoded.containsKey('gate')) {
      final raw = decoded['gate'];
      if (raw is! Map<String, dynamic>) return null;
      final lifted = raw['lifted'];
      final earned = raw['earned_mins'];
      if (lifted is! bool || earned is! int) return null;
      gate = GateReadBack(lifted: lifted, earnedMinutes: earned);
    }
    return UsageToday(extraMinutes: extra is int ? extra : null, gate: gate);
  }
}

/// A gated provider's own ledger for today, as nestwatch reads it back.
final class GateReadBack {
  const GateReadBack({required this.lifted, required this.earnedMinutes});

  /// Whether reported work met the bar today.
  final bool lifted;

  /// Minutes this provider's rungs have raised the gate by today.
  final int earnedMinutes;
}

