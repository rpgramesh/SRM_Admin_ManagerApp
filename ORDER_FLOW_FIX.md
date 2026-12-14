# Admin order-flow fix — 14 Dec 2026

Goal: a paid order placed in SRM_CustomerApp appears in SRM_Admin_ManagerApp.

Customer checkout creates orders/{id} as status=draft,
paymentStatus=unpaid, then updates it to status=pending,
paymentStatus=succeeded after Stripe payment. Both apps use Firebase
project delhinightsapps and collection orders.

## Changes in this fix
- Paid-only filtering: OrderService and ManagerService streams, counts,
  today dashboard, daily sales and getOrders now exclude draft/unpaid
  checkout carts (legacy orders without paymentStatus are kept).
- Order model now carries paymentStatus/orderStage and isPaid.
- Order Dashboard bug fixed: was getCustomerOrders('real-time')
  (always zero), now getAllOrders().
- Kitchen stream/screen now include pending and confirmed orders,
  not only preparing/readyForPickup.
- Admin login gate (lib/screens/admin_auth_gate.dart): staff must sign
  in with Google; access requires Firestore staff/{Firebase Auth UID}
  with role manager, admin, waiter or kitchen. Denied screen shows the
  exact UID to create. ManagerService.hasManagerAccess now checks the
  staff collection (the old managers collection does not exist).
- Order status update writes the order first; order_status_events and
  manager_logs are best-effort so a logging rules problem cannot undo
  a status change.
- Removed a stray duplicate getTodayDashboardData() that sat outside
  the ManagerService class (compile error).
- firestore.rules updated to the merged rules: deployed customer logic
  unchanged, staff read/progress-update added, existing admin
  collections staff-only. NOT yet published to Firebase.

## Still required before orders appear live
1. Publish the merged firestore.rules to Firebase project
   delhinightsapps (deployed rules checked 14 Dec 2026 are
   customer-owner-only, published 11 Dec 2026).
2. Confirm staff/{manager Firebase Auth UID} exists with role manager.
3. Run on Mac: flutter pub get, flutter analyze, then run the Admin
   app, sign in as manager, place a test paid order in the Customer
   app, and confirm it appears in Order Management / Today Orders /
   Kitchen as pending, then move it pending -> preparing ->
   readyForPickup.
4. Later: give the Admin app its own Android applicationId (both apps
   currently use com.delhinights.restaurant_app and cannot co-install)
   and register it in Firebase; collect customer delivery address at
   Customer checkout (currently saved empty).
