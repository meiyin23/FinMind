# FinMind

**AI-Powered Multi-Agent Financial Decision Support System for Proactive Budget Management and Intelligent Group Expense Splitting**

FinMind is a mobile personal-finance app built around three specialized AI agents instead of one general-purpose chatbot. Each agent is grounded in the user's own transaction history rather than guessing: a **Finance Agent** for expense tracking and receipt scanning, a **Spending Forecast Agent** for proactive, conversational budget advice, and a **Group Pool Agent** for shared-expense splitting and settlement.

Built as a solo Bachelor of Software Engineering capstone project at Sunway University.

## Features

- **Receipt scanning** — photograph a receipt; Google Cloud Vision extracts the text and GPT-4o structures it into merchant, amount, date, and category.
- **Budget tracking** — monthly budgets, spending history with search/filter, multi-currency support with automatic conversion.
- **Conversational forecasting** — ask natural-language questions like "can I afford this?" and get a grounded, risk-rated answer with a real multi-turn conversation.
- **Group expense splitting** — create groups, split shared expenses (equal, custom, or itemized from a scanned receipt), and settle balances with the minimum number of transfers.
- **Subscriptions** — a 3-tier paywall (Scan+Forecast, Group Pool, All Access) via RevenueCat and Apple In-App Purchase.

## Tech Stack

- **Mobile:** Flutter (Dart)
- **Backend:** Python, FastAPI
- **Data & Auth:** Firebase (Firestore, Authentication)
- **AI:** Google Cloud Vision (OCR), OpenAI GPT-4o (structuring, classification, conversational responses)
- **Subscriptions:** RevenueCat + Apple In-App Purchase

## Project Structure

- `mobile/` — Flutter app
- `backend/` — FastAPI backend
- `docs/` — Setup log and supporting docs

