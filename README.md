<div align="center">

<img src="docs/images/banner.svg" alt="AI BiBite: snap a meal and know what's on your plate. An AI nutrition assistant built with Flutter, Supabase and Gemini 2.5 Flash." width="100%" />

<br>
<br>

**A mobile nutrition assistant that turns a photo of your plate into calories, macros, allergen warnings and advice tailored to your body and your goals.**

<br>

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-Auth%20%C2%B7%20DB%20%C2%B7%20Edge-3ECF8E?style=for-the-badge&logo=supabase&logoColor=white)
![Gemini](https://img.shields.io/badge/Gemini-2.5%20Flash-8E75B2?style=for-the-badge&logo=googlegemini&logoColor=white)
![Firebase](https://img.shields.io/badge/FCM-Push-FFCA28?style=for-the-badge&logo=firebase&logoColor=black)
![License](https://img.shields.io/badge/License-MIT-2F6F3E?style=for-the-badge)

**[✨ Features](#-features)** · **[🧠 How It Works](#-how-it-works)** · **[🏗️ Architecture](#%EF%B8%8F-architecture)** · **[🔐 Security](#-security-and-privacy)** · **[🚀 Getting Started](#-getting-started)** · **[🗺️ Roadmap](#%EF%B8%8F-roadmap)**

</div>

---

## 📖 About

<img src="lib/assets/images/logo_cropped.png" align="right" width="140" alt="AI BiBite logo" />

Most calorie trackers ask you to search a database, guess the portion and type everything by hand. Most people give up after a week.

**AI BiBite** removes that friction. You take a photo of your meal and the app tells you what it is, how many calories and macros it has, which allergens it may contain and how healthy it is. It also knows your age, height, weight, activity level, goal, allergies and health conditions, so its targets and suggestions are personal rather than generic.

Around that core, AI BiBite gives you a daily dashboard, water tracking, a meal diary, weekly statistics, barcode scanning for packaged food and **Bi**, a chat assistant that suggests meals based on what is left of your daily calories and what you actually have in the kitchen.

> The app's interface is in Turkish. It was built as a personal portfolio project and published on Google Play.

<br clear="right" />

---

## ✨ Features

<table>
  <tr>
    <td width="50%" valign="top">

### 📸 Food analysis
- **Photo analysis** with the camera or gallery, powered by Gemini 2.5 Flash vision
- Meal name, confidence score and **alternative guesses**
- Calories, protein, carbs, fat, fiber and sugar
- Portion detection with automatic value scaling
- **Health score** (0–100) and a healthier alternative
- **Allergen detection** for every meal
- **Manual entry** when you would rather type than shoot
- **Barcode scanning** for packaged food via Open Food Facts

</td>
    <td width="50%" valign="top">

### 📊 Daily tracking
- Personal **calorie and macro targets** calculated from your profile (TDEE)
- Live daily progress on the home dashboard
- Meals grouped as **breakfast, lunch, dinner and snacks**
- **Water tracking** with a weight-based daily goal
- **Meal diary** with a detailed nutrition view per entry
- **Weekly calorie and macro charts**
- Full meal history

</td>
  </tr>
  <tr>
    <td width="50%" valign="top">

### 🤖 Bi, the AI assistant
- A friendly chat that answers nutrition questions and suggests recipes
- **Knows your day:** suggestions respect your remaining calories
- **Quick prompts** to start a conversation with one tap
- **"Cook with what I have":** pick ingredients by meal type and get a recipe, with allergy warnings
- Save recipes you like
- Personal daily tips for breakfast, water, exercise, sleep and vegetables

</td>
    <td width="50%" valign="top">

### 👤 Account and experience
- Email sign-up with **OTP verification** and password reset
- Detailed health profile: goals, allergies, conditions, diet type
- **Light and dark theme**
- Push notifications with Firebase Cloud Messaging
- In-app privacy policy, KVKK notice and data security pages
- Built-in support page

</td>
  </tr>
</table>

---

## 🧠 How It Works

### From photo to nutrition facts

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant A as AI BiBite (Flutter)
    participant E as Supabase Edge Function<br/>gemini-proxy
    participant G as Gemini 2.5 Flash
    participant D as Supabase DB and Storage

    U->>A: Takes a photo of the meal
    A->>E: Image + prompt, with the user's session token
    E->>E: Verify the user and check the daily AI limit
    E->>G: generateContent (API key stays on the server)
    G-->>E: Structured JSON: name, macros, allergens, score
    E-->>A: Response
    A->>A: Scale the values by the detected portion
    A->>D: Save the meal and upload the photo
    A-->>U: Analysis screen with calories, macros and advice
```

### Personal targets

Daily calorie needs are estimated with the **Mifflin–St Jeor** equation, multiplied by an activity factor and adjusted for the user's goal. Protein, fat and carbohydrate targets and the daily water goal are derived from the same profile, so every number on the dashboard is personal.

### Built to respect the AI quota

The free Gemini tier is small, so the app is designed to spend requests only when the user asks for something:

| Technique | Effect |
|---|---|
| Daily cache for the greeting, home tips and recommendation cards | Generated once per day instead of on every screen visit |
| Five recommendation cards in **one** structured request | 5 requests become 1 |
| Recommendations load only when their tab is opened | No background requests when the user just wants to chat |
| No retry on `429 Too Many Requests` | Retries only on `500` and `503`, so a full quota is not hammered |
| Per-user daily limit in the Edge Function | One account cannot use up the shared quota |

---

## 🏗️ Architecture

```mermaid
flowchart LR
    subgraph Device["📱 Flutter app"]
        UI["Screens<br/>home · analysis · diary · chat · stats"]
        SV["Services<br/>GeminiClient · Auth · DailyCalorie · Barcode"]
        UI --> SV
    end

    subgraph Supabase["☁️ Supabase"]
        AUTH["Auth<br/>email + OTP"]
        DB[("Postgres<br/>Row Level Security")]
        ST["Storage<br/>meal photos"]
        EF["Edge Function<br/>gemini-proxy"]
    end

    GEM["🤖 Gemini 2.5 Flash"]
    OFF["🛒 Open Food Facts"]
    FCM["🔔 Firebase Cloud Messaging"]

    SV --> AUTH
    SV --> DB
    SV --> ST
    SV -- "JWT" --> EF
    EF -- "secret API key" --> GEM
    EF -- "usage counter" --> DB
    SV --> OFF
    FCM --> Device
```

### Data model

| Table | Purpose |
|---|---|
| `profiles` | Name, body metrics, activity level, goal, allergies, conditions, diet type |
| `daily_meals` | Meals of the day grouped by meal type |
| `meals_history` | Every analyzed meal with macros and photo |
| `diary` | Diary entries with detailed nutrition, health score and ingredients |
| `water_tracking` | Glasses of water per user per day |
| `chat_messages` | Conversation history with Bi |
| `saved_recipes` | Recipes the user saved from the chat |
| `user_settings` | Notification and language preferences |
| `ai_usage` | Per-user daily AI request counter, used only by the Edge Function |
| Storage: `meal_images` | Uploaded meal photos |

Every table has **Row Level Security** enabled, so each user can read and change only their own rows.

---

## 🔐 Security and Privacy

- **No AI key in the app.** The Gemini API key is stored as a Supabase secret and never ships in the APK. The app talks only to the `gemini-proxy` Edge Function.
- **Authenticated AI access.** The Edge Function validates the user's session token with Supabase Auth and rejects anonymous calls, even ones made with the public anon key.
- **Locked-down proxy.** The model is fixed on the server, request bodies are validated and size-limited, and only `contents` and `generationConfig` are forwarded.
- **Abuse protection.** A per-user daily limit is enforced atomically in Postgres (`increment_ai_usage`), and the counter table is not reachable from the client.
- **Row Level Security** on every table, so users can only reach their own data.
- **No secrets in Git.** `google-services.json`, signing keys and keystores are ignored by Git.
- **Transparency.** The app includes a privacy policy, a KVKK (Turkish data protection law) notice and a data security page. The public privacy policy is available **[here](https://betulaltunyuva.github.io/ai-bibite-privacy-policy/)**.

> AI BiBite gives estimates for general wellness purposes. It is not a medical device and does not replace advice from a doctor or dietitian.

---

## 🛠️ Tech Stack

| Layer | Technology |
|---|---|
| Mobile app | Flutter, Dart, Material 3, Google Fonts (Poppins) |
| Charts | fl_chart |
| Camera and scanning | image_picker, camera, mobile_scanner, Google ML Kit |
| Backend | Supabase Auth, Postgres, Storage, Edge Functions (Deno, TypeScript) |
| AI | Google Gemini 2.5 Flash (vision and text) |
| Product data | Open Food Facts API |
| Notifications | Firebase Cloud Messaging, flutter_local_notifications |
| Local storage | shared_preferences (daily AI cache) |

---

## 📁 Project Structure

```text
ai-bibite/
├── lib/
│   ├── main.dart                     # App entry, Supabase and Firebase setup, theming
│   ├── screens/                      # Home, analysis, meals, diary, profile, settings, auth
│   │   ├── recommendations/          # Chat with Bi, ingredient picker, tips, analysis tab
│   │   └── statistics/               # Weekly statistics
│   ├── services/                     # Gemini client, auth, calorie math, barcode, cache
│   ├── widgets/                      # Weekly calorie and macro charts
│   ├── theme/                        # Colors and theme helpers
│   └── assets/images/                # Logo, mascot, splash
├── supabase/
│   └── functions/gemini-proxy/       # Authenticated Gemini proxy (Deno)
├── supabase_*.sql                    # Tables, columns and RLS policies
├── android/  ios/                    # Platform projects
└── pubspec.yaml
```

---

## 🚀 Getting Started

### Prerequisites

- Flutter SDK 3.x and Android Studio or Xcode
- A [Supabase](https://supabase.com) project
- A [Gemini API key](https://aistudio.google.com/apikey)
- A Firebase project for push notifications

### 1. Clone and install

```bash
git clone https://github.com/betulaltunyuva/ai-bibite.git
cd ai-bibite
flutter pub get
```

### 2. Firebase config

The Firebase config file is not stored in the repository. Download `google-services.json` for the `com.betul.aibibite` Android app from the Firebase Console (**Project settings → Your apps**) and place it at:

```text
android/app/google-services.json
```

### 3. Database

Open the **SQL Editor** in your Supabase project and run the `supabase_*.sql` scripts from the repository root. They create the water tracking, meal history, chat and AI usage tables, add the extra profile and diary columns and set up Row Level Security policies.

Then create a **public** Storage bucket named `meal_images`.

> Some core tables (`profiles`, `daily_meals`, `diary`, `saved_recipes`, `user_settings`) were originally created in the Supabase dashboard and do not have their own script yet. A single migration file for the whole schema is on the [roadmap](#%EF%B8%8F-roadmap).

> The Supabase URL and anon key are configured in `lib/main.dart`. Replace them with your own project's values. The anon key is public by design and protected by Row Level Security.

### 4. AI backend

The Gemini key never goes into the app. Add it as a secret and deploy the proxy:

```bash
supabase secrets set GEMINI_API_KEY=<your_key>
supabase functions deploy gemini-proxy
```

You can do the same from the dashboard: **Edge Functions → Secrets** for the key, and **Deploy a new function → Via Editor** with the contents of `supabase/functions/gemini-proxy/index.ts`. Keep JWT verification enabled.

### 5. Run

```bash
flutter run
```

---

## 🗺️ Roadmap

- [x] Photo and text based food analysis
- [x] Barcode scanning with Open Food Facts
- [x] Gemini behind an authenticated Edge Function
- [x] Quota-aware AI usage with daily caching
- [x] Meal-based ingredient picker in the chat
- [ ] One migration file for a one-step database setup
- [ ] Add a recipe from the chat to the diary with one tap
- [ ] Weekly AI nutrition report
- [ ] English interface
- [ ] Vitamin and mineral breakdown
- [ ] Health Connect and Apple Health integration
- [ ] Return to Google Play with the new version

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).

---

## 👩‍💻 Developer

<div align="center">

<img src="lib/assets/images/logo_cropped.png" width="90" alt="AI BiBite logo" />

**Betül Altunyuva**

Software Engineering Student · Mobile and AI applications

<a href="https://betulaltunyuva.github.io/react-typescript-web-lab/"><img src="https://img.shields.io/badge/Portfolio-2F6F3E?style=for-the-badge&logo=googlechrome&logoColor=white" alt="Portfolio" /></a>
<a href="https://www.linkedin.com/in/bet%C3%BCl-altunyuva-1a2230295"><img src="https://img.shields.io/badge/LinkedIn-0A66C2?style=for-the-badge&logo=linkedin&logoColor=white" alt="LinkedIn" /></a>
<a href="https://github.com/betulaltunyuva"><img src="https://img.shields.io/badge/GitHub-181717?style=for-the-badge&logo=github&logoColor=white" alt="GitHub" /></a>

<br>
<br>

### 🥗 Eat smarter. Track better. Live healthier.

</div>
