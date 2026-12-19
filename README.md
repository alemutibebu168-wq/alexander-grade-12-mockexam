# Alexander's Grade 12 Mock Exam

A React + Vite examination website with Supabase database/authentication.

## Included
- Public home page and shareable exam access codes
- Student name registration
- Timed multiple-choice exams
- Automatic submission and server-side marking
- Result page with explanations
- Admin login, exam creation, question entry, publish/unpublish, copy-link
- Admin results list
- Correct answers are not exposed by the public exam-fetch function

## 1. Create Supabase
1. Create a project at https://supabase.com.
2. Open SQL Editor and run all of `supabase/schema.sql`.
3. Go to Authentication → Users and create your administrator user (email/password).
4. Copy the user's UUID from Authentication → Users.
5. In SQL Editor run:
   ```sql
   insert into public.admin_users(user_id) values ('PASTE-ADMIN-USER-UUID');
   ```
6. In Project Settings → API copy Project URL and anon/public key.

## 2. Run locally
1. Install Node.js LTS from https://nodejs.org.
2. Extract this ZIP and open the project folder in VS Code or a terminal.
3. Copy `.env.example` to `.env`.
4. Fill in `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
5. Run:
   ```bash
   npm install
   npm run dev
   ```
6. Open the local URL printed by Vite.

## 3. Create and publish an exam
1. Open `/#admin` on your site.
2. Sign in using the administrator email/password created in Supabase.
3. Create the exam (default is 50 questions, duration default 90 minutes).
4. Fill each question, all four options, correct answer and optional explanation.
5. Save. The exam appears in the dashboard as a draft.
6. Click Publish. Copy its link and share it in your Telegram channel.

## 4. Deploy free on Vercel
1. Create a GitHub repository and upload the extracted project files.
2. Sign in at https://vercel.com and choose Add New → Project.
3. Import your GitHub repository.
4. Framework preset: Vite. Build command: `npm run build`. Output directory: `dist`.
5. In Project Settings → Environment Variables add:
   - `VITE_SUPABASE_URL`
   - `VITE_SUPABASE_ANON_KEY`
6. Deploy. After each environment-variable change, redeploy.
7. Share links like `https://YOUR-SITE.vercel.app/#exam=EXAMCODE`.

## 5. Important security and operational notes
- Never put the Supabase `service_role` key in this website or in GitHub. Use only the anon/public key.
- The SQL functions keep answer keys out of the public exam-fetch response and calculate marks in the database.
- This starter does not enforce a trusted server-side exam timer, identity verification, anti-cheating controls, or one-attempt-per-student restrictions. A browser timer can be bypassed by a determined user. For high-stakes exams, add server-side attempt/session validation and stronger controls.
- The public result URL contains a submission UUID. Treat it as a private result link; a production system should add a separate unguessable result token and rate limiting.
- Admin dashboard currently supports creating exams and viewing results. Editing/deleting existing question sets and exporting CSV can be added next.
- Keep backups of your Supabase data.
