# Kodai multi-tenant rollout plan

## What store owners will do

1. Register with an email and password, verify the email, then create a store with its name, currency, and time zone. Start with IDR and an explicit time zone for the existing store.
2. Open Pindai, Stok, and Transaksi with an empty store. Add or import products, make a sale, and print or share the receipt.
3. Invite cashiers or managers by email. An invited user signs in and accepts an expiring, single-use invitation tied to the store and their verified email.
4. Pick a store after signing in if the account belongs to several stores. Owners and managers see store-wide reports. Cashiers see their own sales and use the inventory actions their role permits.

## 1. Add store ownership in a staging Supabase project

- Create `stores` for the business identity and settings and `store_memberships` keyed by `(store_id, user_id)` for owner, manager, and cashier roles. Keep personal information in `profiles`. Retire the global profile role after migration. Create the store and its first owner membership in one authenticated, retry-safe transaction after email verification.
- Add `store_id` to products, transactions, and transaction items. Make barcodes unique within a store and use composite foreign keys to enforce store consistency between transaction lines, sales, and products. Preserve historical line names and unit prices when a product is removed. Index memberships by user, products by store and barcode, and transactions by store and timestamp.
- Replace the existing broad policies and global admin checks. Apply membership-based Row Level Security to reads and writes and separately authorize role-specific actions. Validate membership inside checkout, restock, import, and reporting functions, including any function that runs with elevated privileges. An authenticated user without a membership sees no store data. Record role changes and protect the last owner from removal.
- Move receipt uploads to a private bucket with store-scoped object paths. Issue short-lived share URLs from a checked server path. Review existing public receipts before moving or expiring their links. [Supabase RLS guide](https://supabase.com/docs/guides/database/postgres/row-level-security)

## 2. Migrate the existing store

- Back up production and rehearse on a staging copy. Create a legacy store for Anugrah Foto, assign the confirmed owner, map existing admins and staff, and backfill products, transactions, and line items. Reconcile row counts, stock quantities, daily sales totals, and existing receipt access.
- Shop details currently live in Hive. Confirm the correct store name, address, and receipt preferences with the owner and import them once. Keep Bluetooth printer selection on-device and associate it with the active store.
- Version the store-aware API and schedule the client cutover before opening registration. After the migration is verified, remove the old global access paths and block outdated builds that cannot provide a store context. Keep registration closed until that cutover passes staging and production checks.

## 3. Add signup and check the app end to end

- Add email signup, confirmation links for Android and web, sign-in, and password recovery. Keep existing username login available during the account transition. Configure transactional email and signup abuse controls before public launch. [Supabase Flutter signup](https://supabase.com/docs/reference/dart/auth-signup)
- Pass the active store through repositories, CSV import, scanner lookup, checkout, stock adjustments, the web dashboard, and receipts. Clear the cart and reload tenant data when users switch stores or sign out. Discard in-flight responses from the previous store and key any durable cache or offline queue by store and user.
- Keep checkout atomic and idempotent. Derive totals from stored prices and validated quantities, apply stock changes and write the sale in one server transaction, and use the store time zone for daily reports. Test two cashiers selling the last unit and retrying a checkout after a network interruption.
- Test with two stores that use the same barcode. Verify isolation across reads, writes, RPCs, invitations, reports, and receipt storage for owners, cashiers, removed members, and signed-out callers. Rehearse the full owner signup and checkout on Samsung and web, then pilot with the existing store and one new store before opening registration.

## Redesign scope

Use the supplied emerald reference for the existing Flutter POS. Keep the three tabs, live scanner, cart, stock management, and sales history. Use the current shop name and real product and transaction data. Add onboarding and the store picker alongside the backend rollout.
