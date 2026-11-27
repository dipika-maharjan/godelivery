# GoDelivery — App Store Connect copy and review notes

Copy each block into the matching App Store Connect field. Character limits are in brackets; every block below fits.

- **Bundle ID:** `com.godokan.godelivery`
- **Next version:** bump `pubspec.yaml` from `1.0.2+4` to `1.0.3+5` (or higher) before you archive.
- **Seller / copyright holder:** Go Dokan Private Limited

---

## 1. Before you submit (do these first)

1. **Sync the database** (adds `UserStatus`, the user status columns and the `reports` table):
   ```bash
   cd apps/godelivery-api
   npx prisma db push && npx prisma generate
   ```
2. **Add the review login to the API `.env`** and restart the API:
   ```env
   REVIEW_DEMO_PHONES=9800000001,9800000002
   REVIEW_DEMO_OTP=246810
   ```
   These numbers skip the SMS and accept the fixed code. No other number is affected. You can change the numbers and the code; then update section 7.
3. **Create the two demo accounts** on production:
   - **Customer:** in the app, sign in with `9800000001` and code `246810`, then finish signup (name "Apple Review", shop "Review Shop", any Kathmandu address).
   - **Rider:** in the admin panel, go to **Riders → New** and onboard `9800000002` (name "Review Rider", Motorbike).
   - Create 1–2 shipments from the customer account and assign one to the review rider, so both views have data.
4. **Deploy the API and the website.** These pages must load without signing in:
   - https://godelivery.godokan.com/help/privacy-policy
   - https://godelivery.godokan.com/help/terms-and-conditions
   - https://godelivery.godokan.com/help/support
   - https://godelivery.godokan.com/help/delete-account
5. **Record a screen recording** (1–2 minutes, on a real iPhone) that shows: sign in with the demo customer, create a shipment, track it, open an order and tap the flag (Report a problem), then **Account → Privacy & account → Delete account**. Upload it (Google Drive / YouTube unlisted) and paste the link in the review notes. Apple asked GoDokan for this under 2.1, so include it up front.
6. **Test on an iPad** too. The app supports iPad (`TARGETED_DEVICE_FAMILY = 1,2`), and Apple reviews on iPad. Check the share sheet, Download my data and the delete flow.
7. **Screenshots.** Upload 6.9-inch iPhone (1320 × 2868) and 13-inch iPad (2064 × 2752). Suggested 5: home with tracking box, create shipment, live tracking map, shipments list, rider delivery screen.

---

## 2. App information

**Name** [30]
```
GoDelivery: Parcel Delivery
```

**Subtitle** [30]
```
Send & track parcels in Nepal
```

**Primary category:** Business
**Secondary category:** Utilities

**Content rights:** No, the app does not contain, show or access third-party content.

**Age rating:** answer **None / No** to every question. Result: **4+**.
- User-generated content shown to other users: **No.** Order notes and parcel photos are only seen by the sender, receiver, assigned rider and GoDelivery staff.
- Messaging or chat: **No.**
- Unrestricted web access: **No.**

---

## 3. Version page

**Promotional text** [170]
```
Book a pickup in seconds, follow your rider live on the map, and collect cash on delivery — parcel delivery across Nepal, made simple.
```

**Description** [4000]
```
GoDelivery is the parcel delivery service from GoDokan. Book a pickup from your shop or home, and we collect the parcel and deliver it to your customer — with live tracking, cash on delivery and proof of delivery.

FOR SHOPS AND SENDERS
• Book a pickup in a few taps: receiver, address, parcel size and delivery type
• Express, normal and scheduled deliveries
• See the delivery charge before you book
• Cash on delivery: we collect from your customer and settle with you
• Save receivers to your contacts and reuse saved pickup addresses
• Recurring shipments for regular customers
• Download invoices
• Promo codes and campaign offers

TRACK EVERY PARCEL
• Live map of your rider while the parcel is on its way
• Full timeline from pickup to delivery
• Push notifications at every step
• Receivers can track with just the tracking number — no account needed
• Share a tracking link with your customer

FOR RIDERS
• See available pickups and deliveries near you
• Open each stop in your maps app for directions
• Mark pickups and deliveries, collect COD and take the receiver's signature as proof of delivery
• Share live location with the sender and receiver only during a delivery
• Track your earnings and payouts

SAFE AND PRIVATE
• Sign in with your phone number and a one-time code — no password to remember
• Report a problem with any order, rider, sender or receiver; our team reviews reports within 24 hours
• Download your data, deactivate or delete your account at any time from Account → Privacy & account

GoDelivery currently serves customers in Nepal and needs a Nepal mobile number to sign in.

Questions? Email support@godokan.com or call +977-9852002009.
```

**Keywords** [100]
```
courier,parcel,delivery,shipping,tracking,cod,nepal,kathmandu,rider,logistics,package,express,pickup
```

**Support URL**
```
https://godelivery.godokan.com/help/support
```

**Marketing URL**
```
https://godelivery.godokan.com
```

**Privacy Policy URL** (App Privacy section)
```
https://godelivery.godokan.com/help/privacy-policy
```

**Copyright**
```
© 2026 Go Dokan Private Limited
```

**What's New in This Version** [4000]
```
• Privacy & account: download your data, deactivate or permanently delete your account from the app
• Report a problem on any order, rider, sender or receiver
• New Help & support page
• Clearer permission messages and iPad fixes
```

---

## 4. App Privacy (privacy "nutrition label")

**Do you or your third-party partners collect data from this app?** Yes.
**Is any data used for tracking (across other companies' apps or websites)?** **No** for every type.

Answer **Linked to the user: Yes** and **Used for tracking: No** for every row below.

| Data type (Apple's name) | Collected? | Purposes to tick |
| --- | --- | --- |
| Contact Info → Name | Yes | App Functionality |
| Contact Info → Email Address | Yes (optional) | App Functionality |
| Contact Info → Phone Number | Yes | App Functionality |
| Contact Info → Physical Address | Yes (pickup / delivery addresses) | App Functionality |
| Location → Precise Location | Yes (address pins, rider live location) | App Functionality |
| Contacts | Yes (only the contacts the user chooses to save) | App Functionality |
| User Content → Photos or Videos | Yes (parcel photos, receiver signature image) | App Functionality |
| User Content → Customer Support | Yes (feedback, reports) | App Functionality |
| User Content → Other User Content | Yes (order notes) | App Functionality |
| Financial Info → Other Financial Info | Yes (riders' bank account for payouts) | App Functionality |
| Purchases → Purchase History | Yes (shipments booked, COD amounts) | App Functionality |
| Identifiers → User ID | Yes | App Functionality |
| Identifiers → Device ID | Yes (push token, install ID) | App Functionality |
| Usage Data → Product Interaction | Yes (app session counts) | Analytics |

**Not collected:** Health, Fitness, Sensitive Info, Browsing History, Search History, Audio, Gameplay, Advertising Data, Crash Data, Performance Data, Payment Info (no card data; COD and bank transfer happen outside the app).

---

## 5. Pricing, availability, export compliance

- **Price:** Free. No in-app purchases.
- **Availability:** Nepal only (recommended — sign-in needs a Nepal mobile number and the service only operates in Nepal). If you choose more countries, keep the "Regional notes" paragraph in the review notes.
- **Export compliance:** the app only uses standard HTTPS. `ITSAppUsesNonExemptEncryption = NO` is already set in `Info.plist`, so App Store Connect won't ask.

---

## 6. Sign-in information (App Review → Sign-In Required: Yes)

**User name**
```
9800000001
```

**Password**
```
246810
```

(The "password" is the one-time code. Put the rider login in the notes below.)

---

## 7. Notes for App Review [4000]

```
Thank you for reviewing GoDelivery.

WHAT THE APP IS
GoDelivery is the parcel delivery service of Go Dokan Private Limited, Nepal. Shops and individuals book a parcel pickup, our riders pick it up and deliver it, and both sides track it live. The same app has two roles: customers (senders/receivers) and riders (our delivery partners). The screens shown depend on the account's role.

HOW TO SIGN IN
Sign-in uses a phone number and a one-time code sent by SMS. Because SMS only reaches Nepal numbers, these review numbers skip the SMS and accept a fixed code:
• Customer account: phone 9800000001, code 246810
• Rider account: phone 9800000002, code 246810
On the sign-in screen enter the phone number, tap Continue, then enter the code.

WHAT TO TRY
• Customer: tap the + button → enter a receiver and address → book a shipment. Shipments tab → open an order to see the timeline and live map.
• Rider: Jobs tab → request a job → open it from the Deliveries tab to update its status and get directions.
• Without an account: on the welcome screen, enter the tracking number shown on any order to track it as a guest.

ACCOUNT DELETION (5.1.1(v))
Customer: Account tab → Privacy & account → Delete account → type DELETE → Delete permanently.
Rider: Profile tab → Privacy & account → Delete account.
Deletion happens immediately in the app; no email or phone call is needed. The same screen offers Deactivate account (reversible by signing in again) and Download my data. Deletion is only blocked while a shipment is still in transit, and the app explains why. Web: https://godelivery.godokan.com/help/delete-account

REPORTING (1.2)
Open any order → tap the flag icon in the top bar → choose the rider, sender/receiver or the shipment, a reason and details. Reports go to our admin team, who review them within 24 hours and can suspend the reported account. Users see their reports under Privacy & account → My reports. There is no public user-generated content: order notes and photos are only visible to the sender, receiver, assigned rider and our staff.

PERMISSIONS
• Location (when in use): to place the address pin, and for riders to show their position on an active delivery.
• Location in the background (riders only): when a rider turns on live location for a delivery, the sender and receiver keep seeing the rider on the map while the rider uses the navigation app. It stops when the delivery ends or the rider turns it off. Customers are never asked for it.
• Camera / Photos: photos of the parcel being sent.
• Contacts: pick a receiver; only the contacts the user selects are used.
• Notifications: order status updates. The app works fully if declined.

PAYMENTS
GoDelivery sells a physical delivery service that is performed outside the app (guideline 3.1.3(e) / 3.1.5). Charges are paid as cash on delivery or by bank transfer outside the app. There is no digital content and no in-app purchase.

RIDER ACCOUNTS
Riders are delivery partners verified and onboarded by our operations team (identity and vehicle checks), so there is no public rider sign-up. A rider signs in with the phone number we registered.

EXTERNAL SERVICES
Baato Maps and Galli Maps (Nepali map tiles and geocoding), Firebase Cloud Messaging (push notifications), and a Nepali SMS gateway (one-time codes). No advertising or tracking SDKs.

REGIONAL NOTES
The service operates in Nepal only, and sign-in requires a Nepal mobile number (98/97/96 followed by 8 digits). Use the review numbers above.

SCREEN RECORDING
<PASTE LINK TO THE SCREEN RECORDING HERE>

CONTACT
support@godokan.com · +977-9852002009 · +977-9852002011
```

---

## 8. If Apple replies

**2.1 Information Needed (demo account / video).** Confirm the API is running with `REVIEW_DEMO_PHONES` set, and that both demo accounts still exist and are ACTIVE. Then reply:
```
Hello, thank you for the feedback. The demo accounts are active: customer 9800000001 and rider 9800000002, both with code 246810 (no SMS is sent for these numbers). A screen recording of the full flow, including account deletion and reporting, is here: <LINK>. Please let us know if you need anything else.
```

**5.1.1(v) Account deletion.** Reply with the exact path from section 7 and the web URL. Make sure the demo account has no shipment in transit, or deletion will show the "in progress" message.

**2.5.4 Background location.** Reply with the "Location in the background" paragraph from section 7. If they still push back, remove `location` from `UIBackgroundModes` in `ios/Runner/Info.plist` and set `allowBackgroundLocationUpdates: false` in `lib/providers/live_location_sharing_provider.dart`; live location then only updates while the app is open.

**4.2 Minimum functionality / 3.2 internal app.** Reply that the app is a public consumer service: anyone in Nepal can sign up as a customer, book and track parcels, and receivers can track as guests without an account. Only the rider role is invite-only.

**1.2 User-generated content.** Point to the in-app report flow (flag icon on every order), the admin review within 24 hours and account suspension. There is no public feed or chat.

**Keep the demo accounts working** after approval too: Apple re-tests on every update. Don't delete `9800000001` or `9800000002`, and keep the env lines in place.

---

## 9. What changed in the code for this submission

- **API (`apps/godelivery-api`)**
  - `UserStatus` (ACTIVE, DEACTIVATED, SUSPENDED, DELETED) on `User`. The access-token check refuses non-active accounts within 30 seconds, and refresh is refused straight away.
  - `GET /account/deletion-check`, `GET /account/export`, `POST /account/deactivate`, `DELETE /account`.
  - Delete keeps the row for order and payout history, prefixes the phone and email with `deleted_<hex>_`, and removes contacts, notifications, sessions, API keys and push tokens.
  - Signing in again reactivates a DEACTIVATED account. SUSPENDED accounts can't sign in.
  - `PATCH /users/:id/status` lets an admin suspend or reactivate an account.
  - `Report` model plus `POST /reports`, `GET /reports/mine`, and admin `GET /reports` and `PATCH /reports/:id`. The new RBAC resource is `reports`.
  - `REVIEW_DEMO_PHONES` and `REVIEW_DEMO_OTP` give the fixed review login.
- **Web (`apps/godelivery-web`)**
  - Privacy & account panel (shop Account tab, rider Settings).
  - "Report a problem" on the order pages.
  - `/admin/reports`, plus Suspend/Reactivate on the admin user page.
  - `/help/support` and `/help/delete-account`. The privacy policy now covers deletion, reports and location.
- **Flutter app**
  - Privacy & account page (download data, deactivate, delete, my reports, policies, support).
  - Flag button on the customer and rider order screens.
  - Admin "User reports" page.
  - Fixed the privacy policy link (it pointed to a 404).
  - Clearer permission texts, plus a background-location text for riders.
  - Export compliance key in `Info.plist`.
  - iPad share-sheet anchor, so sharing no longer fails on iPad.
