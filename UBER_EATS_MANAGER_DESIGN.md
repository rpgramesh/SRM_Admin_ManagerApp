# Delhi Nights Manager — Uber Eats Manager Style Design

Date: 15 Dec 2026
Reference: https://www.uber.com/au/en/blog/how-to-manage-your-restaurant-on-uber-eats/

Goal: redesign SRM_Admin_ManagerApp as a single restaurant manager portal, modelled on Uber Eats Manager structure, but built for Delhi Nights own Customer app, Firebase project delhinightsapps, and Stripe payments. Do not copy Uber branding, logos, or proprietary UI assets.

## Phase 0 — finish current foundation first

1. Commit local firebase_options.dart web/windows fix.
2. Paid-order end-to-end test: Customer paid order appears in Admin Orders, Today, Kitchen; status pending -> preparing -> readyForPickup updates Customer tracking.
3. Confirm role configuration: manager can set waiter/kitchen/manager/admin; denied account passes after role set.

## Target navigation

Desktop/web: left sidebar. Mobile/tablet: drawer + bottom shortcuts for Home, Orders, Menu, More.

- Home
- Orders
- Menu
- Store
- Performance
  - Sales
  - Top items
- Customers
  - Reviews
  - Customer list
- Marketing
  - Offers
  - Campaigns
- Payments
  - Payouts
  - Refunds
- Reports
- Users
- Settings
  - General
  - Holiday hours
  - Preparation times
  - Documents

Top bar: restaurant name Delhi Nights, store open/closed + Busy Mode toggle, signed-in email/role, sign out.

## Screen design

### 1. Home
Purpose: overview + outstanding tasks, like Uber Eats Manager Home.
- Today cards: sales, paid orders, average order value, pending orders.
- Live order alert strip: new pending orders needing accept/preparing.
- Tasks checklist: menu photos missing, store hours not set, staff without role, low/no stock items, unpaid/draft orders, reviews needing reply.
- Shortcuts: Orders, Menu, Store hours, Offers, Users.

Data: orders (paid only), menuItems, staff, storeSettings, reviews.

### 2. Orders
- Tabs: Live, Scheduled, History, Issues.
- Live: pending, confirmed, preparing, readyForPickup, outForDelivery.
- Filters: date range, status, payment status, search customer/phone/order id.
- Order detail drawer: items, modifiers/notes, customer name/phone/address, payment, timeline, status actions.
- Actions by role: waiter/kitchen update progress; manager cancel/refund request.
- Issues: payment failed, inaccurate, unfulfilled, quality/taste dispute flags.

Data: orders, order_status_events. Missing fields to add in Customer checkout: customerAddress, scheduledFor, orderType pickup/delivery, notes/allergy.

### 3. Menu
- Categories and items list, search, availability toggle (sold out today).
- Edit item: name, description, price, photo, category, spice level, dietary tags, prep time.
- Bulk availability for busy periods.
- Photo missing task feeds Home.

Data: menuItems (existing), menu categories. Manager write already in rules v4.

### 4. Store
- Shop info: name, address, phone, pickup instructions, delivery instructions.
- Opening hours per day, holiday hours.
- Store open/closed manual override, Busy Mode (pause orders / add prep minutes).
- Packaging/materials notes if needed.

Data: new storeSettings/main document. Customer app must read open/closed, busy mode, prep time before checkout.

### 5. Performance / Sales
- Revenue, completed orders, average order value for today/week/month/custom.
- Hourly chart sales/orders/ticket size to find busy times.
- Top selling items, slowest items.
- Recommendations card: create offer for slow item, promote top item.

Data: paid orders aggregation client-side first; later dailySales summary documents if volume grows.

### 6. Customers / Reviews
- Average rating, rating breakdown, reviews list, item-level ratings.
- Reply to review (manager).
- Customer list from users + order history count/spend.

Data: new reviews collection; Customer app adds rating after completed order. Rules: customer create own review for own completed order, public/staff read, manager reply update.

### 7. Marketing / Offers
- Offers: Buy 1 Get 1 Free, Spend More Save More, Free Item With Purchase, percentage off, free delivery.
- Audience: all, new customers, loyalty members.
- Schedule, weekly budget cap, active/paused, redemption count.
- Campaigns later: in-app banner / push notification, not paid Uber ads.

Data: existing promo_codes + user_promo_usage; extend with offerType, audience, startsAt, endsAt, budgetCap, redeemedCount. Customer checkout must validate server-side or by rules-safe fields.

### 8. Payments
- Next payout value/date, past payouts, refunds, fees.
- Stripe balance/payout data requires server endpoint with Stripe secret key; never put secret key in Flutter app.
- Refund action manager-only via server endpoint, writes refund status to order.

Data: server API + payments/payouts summary documents written by server only.

### 9. Reports
- Report types: sales, orders, payments, order accuracy/issues, reviews, menu performance.
- Date range, one-off CSV export first; scheduled email reports later.
- Export from Admin web download; mobile share sheet later.

### 10. Users
- Already built: role dropdown customer/waiter/kitchen/manager/admin.
- Next: page-level permissions per role, invite staff by email, deactivate staff, audit log of role changes.
- Permission matrix:
  - admin/manager: all pages, users, payments, settings, refunds.
  - kitchen: Home, Orders live, Kitchen, Menu availability.
  - waiter: Home, Orders, Customers, Menu read.
  - customer: no Admin access.

Data: staff/{uid} role + permissions map; manager_logs audit.

### 11. Settings
- General: special requests on/off, allergy requests on/off, automatic menu optimisation later, Busy Mode.
- Holiday hours, preparation times default + busy extra minutes.
- Documents: licences/insurance uploads metadata; files in Firebase Storage later, manager-only rules.

## Firestore additions

- storeSettings/main: isOpen, busyMode, busyExtraMinutes, prepMinutes, hours, holidayHours, pickupInstructions, deliveryInstructions, specialRequestsEnabled, allergyRequestsEnabled.
- reviews/{id}: orderId, userId, rating, comment, itemRatings, reply, createdAt.
- offers: extend promo_codes or new offers collection with type/audience/schedule/budget.
- reports/{id}: type, dateRange, createdBy, status, downloadUrl (later).
- manager_logs: audit role changes, refunds, store open/close, busy mode.

Rules: staff read storeSettings, manager write; customers read storeSettings public fields only if split into public doc; reviews as above; offers signed-in read active, manager write.

## Implementation phases

Phase 1 — Manager shell + Home + Orders tabs
- Replace Manager/Admin portal selector with sidebar shell (keep role gate).
- Home dashboard cards + tasks + live pending strip.
- Orders Live/Scheduled/History/Issues tabs using existing paid-order streams.

Phase 2 — Store + Menu control
- Store settings page, hours/holiday/busy/prep time.
- Menu availability toggle + edit price/photo.
- Customer app reads store open/busy/prep before checkout.

Phase 3 — Performance + Reports
- Sales summary, hourly chart, top items.
- CSV reports export.

Phase 4 — Customers/Reviews + Marketing offers
- Reviews collection + Customer rating prompt.
- Offers builder using promo_codes extension.

Phase 5 — Payments + granular Users + Settings documents
- Stripe server endpoints for payouts/refunds.
- Page permissions, invite/deactivate, audit log.
- Documents storage.

## Design style

- Clean white/grey background, dark sidebar, green accent for open/accept, red only for issues/refunds.
- Large readable order cards for kitchen tablet use, status colour chips, one-tap status advance.
- Responsive: sidebar on web/desktop, drawer on phone.
- Keep Delhi Nights branding, not Uber branding.

## Acceptance test per phase

- Sign in as manager, waiter, kitchen, customer-denied.
- Paid Customer order appears live without refresh.
- Role restrictions hide/disable manager-only pages.
- Store closed/busy mode reflects in Customer app (Phase 2).
- Sales totals match paid orders only, draft/unpaid excluded.
