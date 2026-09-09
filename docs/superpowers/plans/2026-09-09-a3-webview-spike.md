# A3 spike: can `webview_flutter` replace `flutter_inappwebview`?

**Answer: for the sign-in, yes. For the endpoint observer, no — and the
workaround is a change of posture rather than a change of package.**

A spike, so the output is a decision to make rather than code. Nothing in
`lib/` changed.

## Why this got more urgent, not less

Two clocks were already running: `flutter_inappwebview` is pinned at exactly
6.1.5 (spec §8.1, "do not float this constraint"), and CocoaPods' registry goes
read-only on 2 December 2026.

Adding iOS on 2026-09-09 started a third. The build log says it plainly:

```
The following plugins do not support Swift Package Manager for ios:
  - flutter_inappwebview_ios
This will become an error in a future version of Flutter.
```

Swift Package Manager is the default in Flutter 3.44; CocoaPods is the
per-plugin fallback. This one plugin is now the reason the iOS build still
needs CocoaPods at all, on a platform that is a stated requirement.

## What the login actually uses

Four things, all in `lib/session/login_page.dart`:

| # | `flutter_inappwebview` | Why |
|---|---|---|
| 1 | `CookieManager.instance().getCookies(url:)` | Read the jar. This is the sign-in. |
| 2 | `onLoadStop` | Page settled — look for the session cookie |
| 3 | `onUpdateVisitedHistory` | SPA route change — look again |
| 4 | `onLoadResource` (with `useOnLoadResource: true`) | Record every URL the page fetches |

## What `webview_flutter` offers, checked against its own API docs

| # | Replacement | Verdict |
|---|---|---|
| 1 | `PlatformWebViewCookieManager.getCookies(Uri)` — "returns a list of existing cookies for the specified domain from all `WebView` instances" | **Direct** |
| 2 | `NavigationDelegate.onPageFinished` | **Direct** |
| 3 | `NavigationDelegate.onUrlChange` | **Direct** |
| 4 | — | **Nothing equivalent** |

`getCookies` is the one that used to block this entirely, and it is checked
rather than remembered: it is on the first-party platform interface, not only
on the third-party `webview_cookie_manager` package that dominates search
results for the same question.

`NavigationDelegate`'s full callback list is `onNavigationRequest`,
`onPageStarted`, `onPageFinished`, `onProgress`, `onWebResourceError`,
`onUrlChange`, `onHttpAuthRequest`, `onHttpError`, `onSslAuthError`. Nothing
there reports a resource the page *successfully* fetched — the two error
callbacks are the only ones that see subresources at all, and only when they
fail. `onNavigationRequest` decides navigations, and an XHR is not one.

## Why item 4 is not a detail

The endpoint observer is what makes this project's central constraint
checkable. `endpoints.dart` opens by saying every path was observed being
requested by StudyGo's own client and **"None was found by probing"**, and
spec §3.2 commits the app to reading one family's own data through paths the
real client already uses. The observer is where that provenance comes from.
`README` says the same thing from the other side: every unknown so far was
found in the debug shell, and the shell's endpoint chips come from
`onLoadResource`.

Lose it and the sign-in still works. What stops working is the mechanism that
licenses the next endpoint.

## The workaround, and why it is a decision rather than a fix

The documented approach is to inject JavaScript that wraps `XMLHttpRequest`
and `fetch`, and post the URLs back over a JS channel.

It would work. It also changes what this app does to StudyGo's page from
*reading* it to *modifying* it. Today the app renders StudyGo's own login page
untouched and watches; that version would run this project's code inside their
document on every load. That is a different answer to "what is this app doing
to their site", on a project whose stated position is a family reading their
own data through the client's own paths — and it is Emre's call, not mine.

## Options, in the order I would put them

1. **Migrate the sign-in, keep the shell's observer on the old plugin.** Both
   packages can coexist; only the login page is on the hot path. This retires
   the SPM and CocoaPods problem for the shipped flow and leaves the
   diagnostic surface as it is. Cost: two webview dependencies.
2. **Migrate wholly and accept the loss.** The catalogue in `endpoints.dart`
   is already populated; the observer is how it grows. If it is not expected
   to grow, this is the cleanest tree.
3. **Migrate wholly and inject the script.** Full capability, at the posture
   change described above.
4. **Do nothing yet.** The plugin works. The dates are 2 December for
   CocoaPods' registry — read-only stops publishing, not downloading — and
   "a future version of Flutter" for SPM, which is undated.

I have not picked one. (1) is where I would start if the observer matters as
much as `endpoints.dart` says it does, but two webview packages in one app is
a real cost and that trade is a judgement about this project's future rather
than about its code.

## Not spiked

Whether `webview_flutter` renders StudyGo's login correctly, and whether the
cookie read returns `__Host-token-master` on a real device. Both need a run
against the live site with a real account, which is Emre's. The API question
is answered; the behavioural one is not.
