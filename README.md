# telegram-private-alerts

A lightweight [Telethon](https://docs.telethon.dev/) userbot that monitors Telegram groups and channels for promo/deal messages and forwards matching alerts (with extracted links and original message URLs) to a private target chat.

## Features

- **Flexible keyword matching:** Case-insensitive, diacritic-insensitive, and order-independent token matching. Wrap a keyword in double quotes (e.g. `/add "galaxy s"`) for exact-phrase order matching, or use `*` (`*:label`) wildcards to match any message when combined with channel/price/exclusion rules.
- **Two-level exclusions:** Global `exclude_keywords` plus optional per-keyword exclusion lists.
- **Rich alert formatting:** Includes matched keywords, optional per-keyword `@user` mentions, source chat title, direct link to the original message (`t.me/...`), message snippet, and extracted URLs.
- **Live config via Telegram:** Manage keywords, exclusions, and watched chats directly from your alert chat using slash commands—changes persist to `config.jsonc`.
- **Historical Alarm:** Automatically flags unusually low prices—even for products not in your keyword list—by extracting cash `R$` prices (ignoring installments, coupons, and shipping) and comparing against similar past deals in a local SQLite cache (`history_cache.db`). Fires when a deal drops below the lookback-window low (default `60` days) by at least `drop_percent` (default `15%`), meets `min_price` (default `R$ 500`) and `min_samples` (default `2`), and isn't on the 6-hour per-product cooldown.
- **History cache & backfill:** New deals from watched chats are indexed into `history_cache.db` automatically (while `test_chats` are never stored). Run `/hist sync` (admin only) to backfill or catch up chats to `db_retention_days` (default `180` days) and prune older entries.
- **Historical price search (`/search`):** Query `history_cache.db` on demand with token or exact `"phrase"` matching, `-exclusions`, `min:`/`max:` price bounds, custom `days:` windows, and `top:N` results (default `3`, deduplicating cross-posts within 24h) along with total matches and median price.

## Setup

1. **Install dependencies:**
   ```bash
   pip install -r requirements.txt
   ```

2. **Configure environment variables:**
   Create a `.env` file in the project root with your Telegram API credentials (from [my.telegram.org](https://my.telegram.org)):
   ```env
   TG_API_ID=123456
   TG_API_HASH=your_api_hash
   TG_SESSION_NAME=telegram_alert_session
   TG_BOT_TOKEN=your_bot_token_here
   HEALTHCHECK_URL=https://hc-ping.com/your-uuid
   HEALTHCHECK_INTERVAL=60
   ```
   (`TG_BOT_TOKEN` is optional but recommended so alerts are sent by a separate bot, instead of your own user, and thus correctly trigger push notifications. Make sure to add the bot to your `alert_chat_id` group or start a DM with it. `HEALTHCHECK_URL` is optional for dead-man's-switch uptime monitoring via Healthchecks.io.)

3. **Create `config.jsonc`:**
   Copy `config.jsonc.example` to `config.jsonc` and edit your watched chats, destination `alert_chat_id`, and keywords.
   You can find numeric `peer_id` values for your groups/channels by running:
   ```bash
   python list_chats.py
   ```

4. **Run the monitor:**
   ```bash
   python telegram_alert.py
   ```

## Slash Commands

Send these commands in your configured `alert_chat_id`:

| Command | Description |
| --- | --- |
| `/list` | List watched chats, keywords, and exclusions |
| `/add <keyword> -<excl> ch:<chat> min:<price> max:<price> user\|users\|u:<user,...>` | Add/update keyword with optional exclusions, channel filter, `R$` price bounds, and `@mention` user list |
| `/add_exclusion <keyword>` | Add a global exclusion |
| `/remove <keyword>` | Remove a keyword |
| `/remove_exclusion <keyword>` | Remove a global exclusion |
| `/add_chat <chat ID> [--exclusive]` | Add a watched chat (username or numeric ID); `--exclusive` limits it to keywords with `ch:` |
| `/remove_chat <chat ID>` | Remove a watched chat |
| `/hist` | Show Historical Alarm status & SQLite cache stats |
| `/hist on` / `/hist off` | Enable or disable Historical Alarm |
| `/hist min <price>` | Set minimum price threshold for Historical Alarm |
| `/hist percent <pct>` | Set % below historical lowest price to trigger alarm |
| `/hist add_chat <chat ID>` | Add a chat to Historical Alarm search scope |
| `/hist remove_chat <chat ID>` | Remove a chat from Historical Alarm search scope |
| `/hist retention <days>` | Set local DB retention timeframe in days (independent of alarm lookback) |
| `/hist sync` | Sync history cache (restricted to `admin_username`) |
| `/search <product> [-<excl>...] [min:<p>] [max:<p>] [days:<N>] [top:<N>]` | Search local history DB for top `N` (default `3`) historical lows |
| `/help` | Show available commands |
