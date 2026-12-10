# Supabase setup

1. Create a Supabase project and run every SQL file in `migrations/` in filename order in the SQL editor (or apply them with the Supabase CLI). Existing projects must run every later migration too, including `202607300004_restock_product_response.sql`.
2. Deploy the username-login Edge Function after applying `202607300003_username_login.sql`:

   ```bash
   supabase functions deploy login-with-username --no-verify-jwt
   ```

   The function uses Supabase-managed `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` environment values; do not add the service-role key to the Flutter app.
3. Create your first user in Supabase Auth, then promote it in SQL:

   ```sql
   update public.profiles set role = 'admin' where id = '<auth-user-uuid>';
   ```

4. Run Flutter without committing keys:

   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://your-project.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=your-anon-key
   ```

5. Build a release APK with the same values:

   ```bash
   flutter build apk --release \
     --dart-define-from-file=config/supabase.local.json
   ```

The anonymous key is designed for clients; RLS is the security boundary. Never put a Supabase service-role key in the app.

### Save the Flutter values once for local development

Copy the template and fill in only the Project URL and publishable key from **Project Settings → API**:

```bash
cp config/supabase.local.json.example config/supabase.local.json
```

Then run `./scripts/run_local.sh` whenever you want to test. The local JSON file is ignored by Git. Alternatively, select **Anugrah Ukui (local Supabase)** and press Run/Debug in VS Code.

The same local JSON file can be reused for release builds:

```bash
flutter build apk --release --dart-define-from-file=config/supabase.local.json
```

## Seed the development users

The `scripts/seed_users.mjs` script creates confirmed Auth users and updates the profiles created by the migration trigger. It is idempotent, so it can be run again without duplicating users.

```bash
SUPABASE_URL=https://your-project.supabase.co \
SUPABASE_SERVICE_ROLE_KEY=your-service-role-key \
PUTRI_PASSWORD='Test123' \
RAPI_PASSWORD='Test123' \
node scripts/seed_users.mjs
```

This creates `putri@gmail.com` as **admin** and `rapi@gmail.com` as **staff**. The service-role key is for this trusted local command only—never add it to Flutter build defines, app source, or Git.

## Store tenancy cutover

Use a disposable Supabase project or local stack to verify signup before changing the live database. The new Flutter build expects the store-tenancy migration. Older builds depend on global data access, which the migration closes.

1. Back up the target database and review its receipt bucket. Deploy the updated legacy username function and test legacy credentials in staging. Run the migrations on staging and check the Anugrah Foto store, existing team, inventory, sales, and stock numbers.
2. Confirm which existing manager owns Anugrah Foto and promote that membership in the SQL editor. Review the selected row before updating it.
   ```sql
   select m.user_id, p.display_name, m.role
   from public.store_memberships m join public.profiles p on p.id = m.user_id
   where m.store_id = '00000000-0000-4000-8000-000000000001';
   -- Replace the example value below with the confirmed account ID.
   update public.store_memberships
   set role = 'owner'
   where store_id = '00000000-0000-4000-8000-000000000001'
     and user_id = '<confirmed-owner-uuid>'::uuid and role = 'manager';
   ```
3. Copy the confirmed shop name, address, and receipt footer from the existing device into Informasi Toko. Choose the printer again for that store on each device. The original on-device settings are preserved for the migration.
4. Enable email confirmation and configure SMTP and rate limits for the production project. Allow `io.kodai.app://auth-callback` and the supported web origins in Supabase Auth redirect settings. Test verification and password recovery on both Android and web with staging email accounts.
5. Exercise a signup, owner creation, an existing username login, invitation acceptance with the intended verified email, staff removal, checkout, and sharing a receipt. Registered store owners create an email-bound code in Tim Toko and share it with their staff. Codes are valid for seven days and can be redeemed once.
6. During production cutover, schedule the migration and updated app release together. Existing receipt QR links keep working from the legacy bucket. The new checkout uses a separate private bucket and shares signed links valid for one hour.
7. Open signup after the production smoke test and pilot with Anugrah Foto and one new store.
