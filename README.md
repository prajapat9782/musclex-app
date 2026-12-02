# MuscleX

A fitness app for athletes: live workout logging with personal records, daily habits and streaks, a community with public journeys, a calorie and macro plan built from your profile, full food logging (search, barcode scan, saved meals, quick add, past days) and a water tracker.

Built with **Flutter** (Android, iOS, web) and **Supabase** (sign-in, Postgres database, Row Level Security).

## What's in this build

| Area | Status |
|---|---|
| Welcome, email sign-up / log-in, password reset | ✅ |
| 6-step profile setup with real calorie maths (Mifflin-St Jeor), metric/imperial | ✅ |
| Home: streak, weekly check-ins, habits, today's workout, calories | ✅ |
| **Live workout**: plan from your split, previous numbers, set logging, rest timer, add/remove exercises, saved on the phone if the app closes | ✅ new |
| **Exercise library**: 128 exercises (75 ranked) with muscles, how-to steps, your best and your rank; filter by body part, muscle, ranked only; search by name, muscle or equipment | ✅ |
| **Workout complete**: duration, volume, sets, new personal records, share to community | ✅ new |
| **Community**: feed (Everyone / Following), cheers, follow, top streaks, search, post an update | ✅ new |
| **Athlete profile**: followers, workouts, streak, 12-week activity, records | ✅ new |
| **Weight tracking**: log weigh-ins (any day), chart with 1M–All ranges and goal line, goal progress, weekly trend, history; newest weigh-in updates your calorie plan | ✅ new |
| **Progress photos**: take or choose photos, stored privately in Supabase Storage, full-screen view, first-vs-latest compare, delete | ✅ new |
| Progress: workouts this week, 7-day calories, records, recent workouts | ✅ |
| Meal plan, food diary, log food (USDA + Open Food Facts), meal details, barcode scanner | ✅ |
| Water tracker, profile settings (theme, accent, units, privacy), account deletion | ✅ |
| **Notifications inbox**: cheers and new followers (created by the database), follow back, swipe to delete, unread badge on Home | ✅ new |
| **Reminders on the phone**: workout reminder on training days, streak alert only if nothing is ticked, water every 2 h; times and days in Profile → Reminders | ✅ new |
| **Strength ranks**: every main lift scored 1–1000 from your best set, body weight and sex; 8 tiers (Rookie → Legend), overall rank from your top 5 lifts, shown in Progress, the exercise library and athlete profiles | ✅ new |
| **Leaderboards** (Community → Ranks): strength (overall or per lift), level and streak, among friends, your country or the world | ✅ new |
| **XP and levels**: XP for sets, workouts, lift bests, habits, meals, water, weigh-ins and posts; level card on Home | ✅ new |
| **Daily quests**: 3 new quests a day on Home with Claim buttons | ✅ new |
| **Medals**: 14 medals with progress (Profile → Home level card → Achievements); rank-ups, XP and medals shown after each workout | ✅ new |
| **Weekly challenges** (Community → Challenges): 3 new challenges every Monday (workouts, sets, tonnes lifted, habits, food, water, weigh-ins, cheers), join, live standings, XP when finished | ✅ new |
| **Invites**: personal 6-character code (Profile → Friends, or Community), share it; a friend who enters it in their first 14 days follows you back and you both get 100 XP | ✅ new |
| **Share images**: workout summary card (time, volume, sets, PRs, rank-ups, streak) and strength rank card, shared to any app | ✅ new |
| **Health sync** (Profile → Apple Health / Health Connect): steps tick the 10,000-steps habit, weigh-ins from the last 30 days are imported, finished workouts are saved as strength training | ✅ new · needs a phone build to test |
| **Muscle map** (Progress): front and back body coloured by sets in the last 7 days, or by strength tier; tap a muscle for its sets, best lift and matching exercises | ✅ new |
| **Welcome notification**: every new athlete gets a welcome in their inbox after setup, pushed to their phone as soon as it's registered | ✅ new |
| **Push notifications** (Firebase Cloud Messaging): cheers and new followers reach the phone even when the app is closed; shown with flutter_local_notifications while it's open; tapping opens the right screen | ✅ new · turns on when the Firebase files are added |
| News | ⏸ on hold |

## Run it

Install [Flutter](https://docs.flutter.dev/get-started/install) (3.50 or newer), then:

```bash
flutter pub get
flutter run
```

Pick your phone, an emulator, or Chrome. The app already points at the `musculX` Supabase project (see `lib/app/env.dart`); the publishable key is safe to ship because Row Level Security protects every table.

To use a different Supabase project:

```bash
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Optional: `--dart-define=APP_LINK=https://...` adds your store or website link to invite and share messages.

Optional: `--dart-define=USDA_API_KEY=...` (free from https://fdc.nal.usda.gov/api-key-signup) adds generic foods to search.

## Database

`supabase/migrations/` holds the full schema, in order:

1. `0001_init.sql` — profiles, food entries, saved meals, water, habits, weight
2. `0002_workouts_community.sql` — exercises, workouts, sets, follows, posts, cheers, and the community functions
3. `0003_grants_and_policy_tuning.sql` — table permissions and faster access rules
4. `0004_notifications.sql` — notification inbox filled by triggers on cheers and follows
5. `0005_progress_photos.sql` — private `progress-photos` storage bucket (one folder per user) and the photo list
6. `0006_gamification.sql` — strength standards and scores, XP events, quests, medals, leaderboards and country
7. `0007_exercise_library.sql` — 104 more exercises, 52 of them with strength standards
8. `0008_challenges.sql` — weekly challenges, entries, standings
9. `0009_invites.sql` — invite codes and rewards
10. `0010_push.sql` — device tokens and the trigger that calls the `push` Edge Function
11. `0011_welcome.sql` — welcome notification for every new athlete

All eleven are already applied to `musculX`. For a new project, run them in the SQL editor in that order.

### Privacy model

- Every table has Row Level Security: you can only read and write your own rows.
- Other athletes are only reachable through four functions — `community_feed`, `top_streaks`, `search_athletes`, `athlete_profile` — which return name, goal, streak, posts and top lifts for **public** profiles only. Weight, age, food and water are never shared.
- Progress photos live in a private bucket; each user can only upload to, read and delete files in their own folder. Links expire after an hour. Deleting the account removes the files first.
- Notifications are created only by database triggers; users can read, mark read and delete their own, never create or edit them.
- Scores, XP, quests and medals are worked out only by the database (triggers and functions), so the app can't fake them. Leaderboards show name, country and score, never body weight.
- Turning off "Public progress" in Profile hides you from the feed, search and leaderboards immediately.

## Logo, icons and splash

The MuscleX mark is two crossed dumbbells forming an X, volt lime (#C6F432) on near-black (#0E0F0C). Sources live in `assets/brand/` (`make.py` draws the SVGs, `render.js` turns them into PNGs; `preview.png` shows every use).

- App icons (Android adaptive + themed, iOS, web): `dart run flutter_launcher_icons`
- Splash (Android incl. 12+, iOS, web): `dart run flutter_native_splash:create`
- Notification icon: `android/app/src/main/res/drawable-*/ic_stat_notify.png` (white silhouette, tinted lime), used by reminders and Firebase pushes.

![Brand preview](assets/brand/preview.png)

## Push notifications (Firebase)

App id: **app.trance.musclex** (Android and iOS). Everything is wired; it switches on when these are added:

1. **Firebase console** → add an Android app and an iOS app, both with id `app.trance.musclex`.
2. **Android**: put `google-services.json` in `android/app/`.
3. **iOS**: drag `GoogleService-Info.plist` into Xcode under `Runner` (tick "Copy items" and the Runner target). In Xcode → Signing & Capabilities, check Push Notifications is listed, and upload your APNs key in Firebase → Project settings → Cloud Messaging.
4. **Server**: Firebase → Project settings → Service accounts → Generate new private key. In Supabase → Edge Functions → Secrets, add `FIREBASE_SERVICE_ACCOUNT` with the whole JSON as the value.

How it works: a cheer or follow creates an inbox notification → a database trigger calls the `push` Edge Function (`supabase/functions/push`, signed with a secret kept in Vault) → it sends to that athlete's phones through FCM and forgets uninstalled devices. Signing out removes the phone.

## Project layout

```
lib/
  main.dart            app start, Supabase, theme
  app/                 env, theme (dark/light, accent, units), router
  data/                models, Supabase access (repo.dart), signed-in state
  logic/               calorie maths, dates & streaks, food search, workout plans, workout draft, reminders
  ui/kit.dart          shared widgets
  screens/             one file per screen
test/                  unit tests for calculations and reminder scheduling
supabase/migrations/   database schema
design/                UI design source (screens from the design canvas)
```

## Checks

```bash
flutter analyze
flutter test
```

## Going live

1. **Accounts**: Apple Developer ($99/year), Google Play Console ($25 once).
2. **Supabase auth**: in Authentication → URL Configuration, set the Site URL to your website or app link, and customise the confirmation email.
3. **Build**: `flutter build appbundle` (Play Store) and `flutter build ipa` (App Store; needs a Mac with Xcode). Test first with Play internal testing and TestFlight.
4. **Health sync**: in Xcode, Runner → Signing & Capabilities, check that HealthKit is listed (the entitlement file is already set). Google Play asks for a Health Connect declaration form for the steps, weight and exercise permissions.
5. **Store requirements** for health & fitness apps: privacy policy URL, in-app account deletion (done — Profile → Delete account), health disclaimer (shown in setup and Profile), camera and photo library permission text (set in `ios/Runner/Info.plist` and the Android manifest).
