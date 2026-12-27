# Akilil admin panel guide

The admin panel is at `/admin`. It is for the Akilil team, not for professionals.

## Signing in
- You need an email, a password and the 6-digit code from your authenticator app.
- On your first sign-in you are asked to set up two-step sign-in. Keep the recovery codes somewhere safe; each one works once.
- If someone loses their phone, an admin opens their account and uses **Reset two-step sign-in**. Confirm who you are talking to first.

## Roles
| Role | Can see and do |
|---|---|
| **Admin** | Everything: money, settings, staff, the audit log and clinical notes |
| **Support** | Crisis alerts, safety plans, bookings, groups, video sessions, accounts, professionals and family members |
| **Moderator** | Community posts and reports, reviews, recipes and live streams |

To add someone to the team, use **Accounts → Add staff member**. They get an email to set their password. To change someone's access, use **Accounts → ⋯ → Staff roles**. The last admin cannot be removed.

## Daily queues
The dashboard opens on **Needs attention**, which shows only the queues your role can act on.

1. **Crisis alerts:** reach out first, then record what you did.
2. **Professionals to verify:** open the professional and check each document under **Verification documents**. Approve, ask for a new copy, or reject. Opening a document is recorded in the audit log.
3. **Payouts to send (admin):**
   - **Start** marks the payout as processing, so nobody sends it twice.
   - **Mark sent** needs the transfer reference.
   - **Mark failed** returns the money to the professional's available balance and tells them why.
4. **Community reports:** **Remove content** closes every open report about the same post. **Dismiss** keeps the post.
5. **Reviews reported:** hiding a review also takes it out of the professional's rating.

## Money (admin)
- **Cancel & refund** on a booking returns everything not already refunded to the client's wallet and reverses the professional's earning. Both people get the reason.
- **Cancel & refund** on a group meeting refunds every seat.
- **Refund** on a transaction works by type:
  - Wallet payments and gifts go back to the wallet.
  - Card top-ups go back to the card through the payment provider and are taken out of the wallet. This is refused if the money has already been spent.
- **Adjust wallet** adds or removes credit with a reason. It cannot take a balance below zero.
- Ledger rows are never edited; every correction is a new row. Use **Export CSV** on Transactions for accounting. The export respects the current filters.

## Accounts
**Suspend** signs the person out on every device and blocks sign-in. A professional also stops taking bookings. **Reactivate** reverses it. The reason is kept in the audit log.

## Platform settings (admin)
Changes take effect within five minutes, with no deploy.
- Akilil's fee for sessions, group seats and gifts. It applies to payments made after the change.
- Minimum ages for live viewing, gifting and teen sign-in, and the cooking lead time.
- Pausing new client sign-ups or professional applications.
- A short **notice** shown at the top of both apps, for example before maintenance.

## Message everyone (admin)
Sends one message, in the app and by email, to all clients, all professionals, professionals still waiting for verification, or everyone. It cannot be recalled.

## Audit log
Every change made by staff is recorded with who, when, from where, and before/after values. Passwords, two-step secrets, journal text, messages, notes and safety plans are stored as `[redacted]`.

## Free and paid sessions
- **Free:** a request until the professional accepts. They can decline.
- **Paid:** confirmed as soon as it is paid. The professional cannot decline it, only cancel it, and that always returns the full amount to the client's wallet.

To remove every one-to-one session from both apps, make a backup first, then run on the server:
`docker compose exec app php artisan akilil:clear-sessions`
Unfinished paid sessions are refunded. Notes, reviews and payment history stay.
