<img src="docs/promo/icon.png" width="144" alt="RydeME Partner">

# RydeME Partner

**v0.6.2 · Quick Phone Access · Windows · GTA VI 1.0.2.1 · VISE 1.0.0**

[Download RydeMe v0.6.2](https://github.com/diskondire/RydeME-Partner/releases/download/v0.6.2/RydeMe.v0.6.2.zip) · [Manual installation and checksum](rydeme-partner/releases/v0.6.2/) · [Previous v0.6.1 package](rydeme-partner/releases/v0.6.1/)

RydeME Partner is an independent ride-hailing career mod for GTA VI. Choose the requests you want, pick up riders in Leonida and build your reputation as a driver.

![A two-rider RydeLite request with fare, pickup distance and destination on a night drive through Leonida](docs/promo/ride-request.jpg)

**Watch on YouTube** · [RydeME Partner](https://youtu.be/6NcjltviNl0) · [Gameplay showcase](https://youtu.be/_jzvUW1z7dE) · [Earlier driver app preview](https://www.youtube.com/watch?v=iQPxPm1qmlg)

[Explore the driver app](#driver-app) · [See the v0.7 preview](#gameplay-showcase)

[Installation and rollback](rydeme-partner/README.md#installation) · [Driver guide](rydeme-partner/README.md#driver-guide) · [Changelog](CHANGELOG.md) · [Research register](docs/research/README.md) · [Master coordination](docs/ai/MASTER-COORDINATION.md) · [Master specification](docs/ai/master-specification.md)

[Trello board](https://trello.com/b/7eM3HZRl/gta6-rdyme-partner) · [Roadmap](rydeme-partner/ROADMAP.md) · [Earlier performance tests](docs/testing/performance-vise-0.9.5.md) · [Historical UI notification previews](docs/screenshots/0.4/hud/) · [Historical group ride preview](docs/screenshots/0.4/group-ride.png) · [Historical driver chooser preview](docs/screenshots/0.4/career-drivers.png)

## v0.6.2 hotfix

[Release notes](https://github.com/diskondire/RydeME-Partner/releases/tag/v0.6.2) · [Verification and owner UAT](docs/testing/0.6.2-uat.md)

- **Quick Phone Access** opens RydeME when you open the phone online. Press Back from Home to use the native phone menu. To turn it off, go offline and open **Settings → Configuration → Quick Phone Access**. New and upgrading players start with it on unless they saved an off preference.
- **Vehicle eligibility** includes the Aleutian and Cavalcade XL for eligible XL bookings. Ordinary rides still take up to three passengers. RydeVans remains a separate Shuttle service.
- **Career resets** verify booking preferences and ride types along with career data. The phone and HUD also show clearer boarding, safety and service availability information. See the [changelog](CHANGELOG.md).

## Installation

**Upgrading a customised copy?** Read the [upgrade and rollback guide](rydeme-partner/releases/v0.6.2/) first.

1. Close GTA VI, the launcher and any tools that monitor your settings.
2. Back up your `scripts` folder (including hidden files), profiles and story saves.
3. Install the full [VISE 1.0.0 runner](https://github.com/letilav0/VISE/releases/tag/v1.0.0).
4. Download the [RydeME v0.6.2 manual ZIP](https://github.com/diskondire/RydeME-Partner/releases/tag/v0.6.2). Check its SHA-256 against the published checksum, then extract it outside the game folder.
5. Copy the extracted `scripts` folder into your main GTA VI folder. **Merge the folders** and overwrite only matching RydeME runtime files. Keep `scripts/.data`, your settings and other mods.
6. Launch GTA VI and look for `v0.6.2 loaded` in `vise.log`.

## RydeVans in v0.6.1

- **Drive a Vapid Shuttle.** Enable Group in Booking preferences. While offline, choose RydeVans on page three of Ride Types with five accessible free passenger seats. Carry four or five riders between hotels or between a hotel and VCIA. Switch RydeVans off to restore your usual choices.
- **Find a pickup across the city.** The first offer favors the nearest reachable pickup. Later offers rotate locations. After a hotel-to-hotel offer, qualifying airport trips get priority. The target is roughly 55% airport and 45% hotel transfers across many offers. Road access, trip limits and nearby stops affect what you see.
- **Get paid for longer approaches.** RydeVans adds $12 per pickup kilometre beyond 3.5 km, up to $120 in total pickup compensation. The quote locks at acceptance.
- **Follow the active ride** on your phone. Check Driver updates if no pickup is reachable. Confirmed unrelated NPC combat can cancel a pickup without breaking your streak.

## Career progression

- **See what you’ve earned.** Open **Career → Perks & Rewards** to compare all five tiers and check how many protections remain. **Developer → Driver → Preview Benefits** shows simulated progress.
- **Cancel before pickup.** From Silver, an eligible early cancellation automatically uses one daily and one weekly allowance. The confirmation shows the consequence. A voluntary cancellation earns $0 and ends your streak. If either limit is reached, the ordinary review applies with no BuckMe or wallet deduction.
- **Keep a streak at Diamond.** Once per game day, choose **Decline & keep streak** on the phone while you have a streak. An ordinary decline or expired request still ends it.
- **Tune your requests.** Choose Reduced or Normal RydePool frequency at Silver. Gold adds Off and a trip length preference. Diamond adds two saved presets and an optional preferred trip purpose for Lucia and Jason.
- **Plan around your tier.** Platinum and Diamond get extra weight for selected trip purposes when the planning range reaches 7 km. Your tier also determines the wait after wanted stars clear.
- **Watch the pickup timer.** A waiting passenger can send one short HUD reminder per pickup. The existing clock still determines grace and deductions.

[Compare tier limits and reset times](rydeme-partner/README.md#career-rules)

## Returning from v0.5.5

- **More passenger variety.** The catalogue includes 745 looks across 521 models. Lucia and Jason select riders to suit the trip, with nearby passengers as a fallback. Each driver keeps a separate recent passenger history to reduce repeats.
- **Optional conversation.** Go offline and open **Settings → Configuration → Passenger conversation**. It starts off.
- **Driver controls.** Developer Home brings Overview, Scenario, Driver and Runtime together. Developer earnings remain simulated. Profile resets require a fresh confirmation for the same driver and save.
- **Multi-stop rides.** Group and RydePool check who has left and who remains seated before continuing. Wanted status is checked again before payment.
- **Payment safeguards.** Paid rides use a single bank submission with no wallet retry. An unavailable or full bank can prevent payment. If you see **Unconfirmed**, stop paid driving, preserve your saves and check your balance, receipt and earnings. An unresolved payment can block new paid jobs and resets for that driver.

## Booking and reward rules

Before you accept a ride, check why the passenger is travelling and how many stops you’ll make. You have 30 seconds of active game time to decide.

- **Hotel or airport?** You can take riders to and from hotels, motels, inns and resorts. Trips between accommodation and the airport count as airport transfers.
- **Travelling together?** Standard Group bookings collect up to three riders together. On RydePool, you collect them at separate stops and take them to a common destination or separate destinations.
- **Taking the bike?** RydeBike offers solo trips on supported motorcycles with a free rear seat.
- **Prefer shorter trips?** Open **Career → Booking preferences**. You can turn off Group rides at any level. Silver (10 trips) lets you reduce RydePool offers. Gold (30 trips) lets you turn them off and choose Short, Long or Any.
- **How far can you drive?** You start with a 7 km trip limit. After 10 trips and at least one review, your rating sets the limit. A rating of 4.80 or higher unlocks trips up to 10 km.
- **What pays extra?** With default fares, Group adds $6 and RydePool adds $16. Ordinary pickup allowances reach $18. RydeVans can pay up to $120 for the approach.
- **Bonuses can stack.** Earn $50 at five consecutive rides in a shift and another $150 at ten. Your fifth ride of the in-game day pays a $100 bonus, and your twentieth of the week pays $500.

## Driver app

| Home | Ride Types |
| :---: | :---: |
| ![Home with earnings, driver rating and dispatch status](docs/promo/home.jpg) | ![Ride Types showing vehicle requirements for XL and premium rides](docs/promo/ride-types.jpg) |
| **Activity** | **Help Centre** |
| ![Completed trips with individual fares and ratings](docs/promo/activity.jpg) | ![Help Centre topics for rides, payments and driver safety](docs/promo/help-centre.jpg) |

Select an image to enlarge it. Screens and controls vary by build.

<details>
<summary>Earlier driver app screenshots (v0.4)</summary>

<p align="center">
  <img src="docs/screenshots/0.4/home.png" width="30%" alt="RydeME Partner Home">
  <img src="docs/screenshots/0.4/ride-types.png" width="30%" alt="RydeME Partner Ride Types">
  <img src="docs/screenshots/0.4/activity.png" width="30%" alt="Activity and ride history">
</p>

</details>

### 📱 Driver app pages

You can go online on foot. Requests start once you’re driving an eligible vehicle with a free seat and a ride type enabled.

- **Home** — Check your earnings, completed trips, driver rating, demand and available bonuses at a glance.
- **Ride Types** — Choose the services you want to offer and see which ones your vehicle qualifies for.
- **Activity** — Review previous trips, earnings, receipts and driving performance.
- **Career** — Track your reputation, unlock membership benefits, view achievements and manage driver profiles.

### 🚕 Ride Services

The XL definitions below describe the **v0.6.2**. The published v0.6.1 ZIP retains the earlier XL eligibility checks. See the [current vehicle policy](rydeme-partner/README.md#ride-types-and-vehicle-eligibility).

| Ride service | Vehicle category | Passengers per booking, excluding the driver |
| --- | --- | --- |
| RydeBike | Supported motorcycles | 1 |
| RydeLite | Affordable everyday car rides | Up to 3 |
| RydeGo | Standard car rides | Up to 3 |
| RydeXL | Eligible larger SUVs and MPVs | Up to 3 |
| RydePlus | Eligible premium vehicles | Up to 3 |
| RydePlus XL | Eligible premium larger SUVs and MPVs | Up to 3 |
| RydeBlack | Eligible executive vehicles | Up to 3 |
| RydeVans | Vapid Shuttle only | 4 or 5 |

XL describes the vehicle's larger size. Ordinary Group and RydePool bookings retain their three-passenger limit, plus the driver. The actual booking depends on accessible free seats and enabled booking preferences. Ride Types checks model eligibility, passenger access, vehicle condition and driver rating.

RydePool is a booking type available on RydeLite, RydeGo and RydeXL. It collects two or three riders at separate pickups for shared or individual destinations. RydeVans remains a standalone dispatch mode selected while offline.

### 🏆 Driver Career & Rewards

- Progress through five membership tiers, from Bronze to Diamond.
- Discover the benefits available at each membership level.
- Track milestones, achievements and driving performance.
- Review your safety history and understand any driving restrictions.

### ⚙️ More Control & Customisation

- **Driver Profiles** — Maintain separate driving careers for Lucia and Jason.
- **Help Centre** — Access useful guides and frequently asked questions directly from the app.
- **Daylight Contrast** — Improve screen visibility when driving during the day.
- **Customisable Settings** — Adjust your gameplay preferences directly from your phone.
- **Improved Navigation** — Move between screens using a simpler, controller-friendly interface.

### 🎮 Getting Around

| Button | Action |
|---|---|
| LB / RB | Switch between main pages |
| D-Pad | Navigate menus |
| X | Open Settings |
| Y | View Driver Updates |

**Phone shortcuts**

Ride Types shows all eight services across three pages. In Activity, press Left or Right to switch between Rides, Earnings and Insights. You’ll find the Help Centre in both Career and Settings. Go offline before switching between Lucia and Jason.

### ⚠️ Known Issues

In-game checks remain open for phone button colour and focus, keyboard and controller input, allowance resets across reloads, wanted holds, payments and passenger cleanup. A passing offline test does not establish native behaviour.

- **A brief pause at pickup.** The game can stutter when a passenger appears, especially on your first pickup. We’re also looking into separate performance warnings from the VISE menu.
- **RydeBike passengers can struggle to get on.** Stop within two metres. If the rider still can’t get on after five seconds, the mod can try seating them once. We still need to check that fallback in game and test more bikes.
- **Hotel and airport stops.** The game uses the existing pickup and drop-off points. We haven’t checked whether they line up with the valet area at each location.
- **Crash after a cinematic jump.** We’ve had a report of the game crashing after a jump. We don’t know what caused it yet. If it happens to you, please [tell us where you were and what happened](https://github.com/diskondire/RydeME-Partner/issues).

RydeME Partner remains under active development. Feedback and bug reports are always welcome through [GitHub Issues](https://github.com/diskondire/RydeME-Partner/issues).

*Go online. Accept a ride. Build your reputation.*

## Gameplay showcase

### v0.7 preview · Where are riders waiting?

Check the demand map before you head across town. The preview shows Little Cuba highlighted on the map and a ride offer with a surge bonus. **v0.7 is in development.** The download above is v0.6.2.

![Development preview of the demand map, ride offer and phone route in Vice City](docs/promo/demand-preview.jpg)

### One trip, several stops

Compare the full route on your phone with the compact request on the road. This test shows three RydePool riders and six stops. For four or five passengers, use **RydeVans** with the Vapid Shuttle.

![Three RydePool pickups and three drop-offs shown on the phone and driving HUD in test mode](docs/promo/multi-stop.jpg)

## Community feedback

When reporting a bug, include your game and mod versions, what you were doing, what you expected and what happened instead.

## Project files

Work on `develop` for development, testing, research and documentation. Stable public releases use `main`. See [branches and checkpoints](docs/ai/MASTER-COORDINATION.md#branches-and-checkpoints).

[Game scripts](rydeme-partner/scripts/) | [Tests](rydeme-partner/tests/) | [Build tools](rydeme-partner/tools/) | [Release archive](rydeme-partner/releases/) | [Documentation and agent handoffs](docs/README.md)

## AI usage disclosure

The project uses AI tools to assist with coding, refactoring, debugging, technical research, documentation, interface design, graphical assets, gameplay planning, code analysis and automated testing.

People set the creative direction, choose features and decide development priorities. AI-assisted implementations are subject to review, refinement and in-game testing. They may still contain errors or cause compatibility issues and unexpected behaviour.

## Credits

RydeME Partner began as a fork of [OberDriver by armaku-mods](https://github.com/armaku-mods/OberDriver). The original developer's work provided the foundation for this independent project, which focuses on expanding ride-hailing into a driver career.

Credit remains with the original creators, including armaku-mods, the VISE developers and contributors from the wider modding community.

[MIT license](LICENSE) · Adapted destination data is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). See the [full credits](rydeme-partner/README.md#credits).
