# Binisoft on Firebase Hosting

One Firebase Hosting site serves the static landing page at `/`, Flutter admin at
`/admin/`, and the Vite marketplace at `/shop/`. Hosting routes marketplace
API requests to Cloud Functions and handles direct links to individual shops.

## Set up the Firebase project

Create a Firebase project and activate the Blaze plan for Cloud Functions and
Storage. Enable email/password sign-in, create the default Firestore database
and provision the default Storage bucket. For the `binisoft-ad` project, the registered Web app configuration is
checked in at `env/binisoft-ad.web.json`. Add the target
Hosting domain to Firebase Authentication's authorized domains if it is missing.

## Build and deploy

Use Flutter, Node, Python 3 and the Firebase CLI. Check out
[kresha325/Binisoft-marketplace](https://github.com/kresha325/Binisoft-marketplace)
beside this repository or set `MARKETPLACE_DIR` to its checkout.

```bash
firebase login
PROJECT_ID="$(python3 -c 'import json; print(json.load(open("env/binisoft-ad.web.json"))["projectId"])')"
FIREBASE_WEB_CONFIG=env/binisoft-ad.web.json ./tool/assemble_unified_hosting.sh
firebase deploy --project "$PROJECT_ID" --config firebase.unified.json
```

The deploy uses the selected project's default Hosting site. Verify email/password
sign-in, product creation with an image, the public catalog and an order from
`https://<project-id>.web.app/shop/`. Test a cold load of the admin on mobile
before moving traffic from the previous deployment.
