There is no single “magic” Playwright selector that bypasses Cloudflare. You usually combine:

1. A realistic Chrome browser context  
2. Waiting for the Cloudflare interstitial / Turnstile widget  
3. Clicking the Turnstile checkbox/button if it appears  
4. Reusing the `cf_clearance` cookie / storage state  
5. If still blocked: residential proxy, anti-detect browser, CAPTCHA-solving service, or API endpoint

Below is a practical Python Playwright approach.

---

## 1. Use a more realistic browser context

Cloudflare checks things like:

- User-Agent
- Headless mode
- `navigator.webdriver`
- Locale/timezone
- IP reputation
- Browser fingerprint
- Behavior / timing

A good starting point is to use installed Chrome if possible, disable the automation flag, and set a normal-looking locale/timezone.

```python
from playwright.sync_api import sync_playwright, TimeoutError as PlaywrightTimeout

UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
)


def add_stealth(page):
    page.add_init_script("""
      Object.defineProperty(navigator, 'webdriver', { get: () => undefined });

      window.chrome = window.chrome || { runtime: {} };

      Object.defineProperty(navigator, 'languages', {
        get: () => ['en-US', 'en']
      });

      if (!navigator.plugins.length) {
        Object.defineProperty(navigator, 'plugins', { get: () => [1] });
      }
    """)


def handle_cloudflare(page, success_selector=None):
    # Wait briefly to see if a Cloudflare interstitial appears.
    try:
        page.wait_for_selector(
            "text=/Just a moment|Verify you are human/i",
            timeout=8000
        )
    except PlaywrightTimeout:
        pass

    has_challenge = False
    try:
        has_challenge = (
            page.locator("text=/Just a moment|Verify you are human/i").count() > 0
            or page.locator("iframe[src*='turnstile']").count() > 0
        )
    except Exception:
        pass

    if not has_challenge:
        return

    # Give the widget time to render.
    page.wait_for_timeout(2500)

    # Cloudflare Turnstile checkbox is often inside an iframe.
    try:
        frame = page.frame_locator("iframe[src*='turnstile']")
        for selector in (
            "#checkbox",
            "#response",
            "input[type='checkbox']",
            "div[role='presentation']"
        ):
            el = frame.locator(selector).first
            if el.is_visible(timeout=1000):
                el.click()
                break
    except Exception:
        pass

    # Some Cloudflare managed challenges show a button on the main page.
    try:
        page.get_by_role("button", name="Verify you are human").first.click(timeout=8000)
    except Exception:
        pass

    # Wait until the real page appears.
    if success_selector:
        page.wait_for_selector(success_selector, timeout=60_000)
    else:
        page.wait_for_function(
            "() => !document.title.toLowerCase().includes('just a moment')",
            timeout=60_000
        )


with sync_playwright() as p:
    browser = p.chromium.launch(
        headless=False,
        # Uncomment if you have Chrome installed. Often helps with fingerprinting.
        # channel="chrome",
        args=[
            "--disable-blink-features=AutomationControlled"
        ],
    )

    context = browser.new_context(
        user_agent=UA,
        viewport={"width": 1920, "height": 1080},
        locale="en-US",
        timezone_id="America/New_York",
        extra_http_headers={
            "Accept-Language": "en-US,en;q=0.9"
        },
    )

    page = context.new_page()
    add_stealth(page)

    url = "https://example.com"
    page.goto(url, wait_until="domcontentloaded")

    # Replace "h1" with a stable element that exists on the real page.
    handle_cloudflare(page, success_selector="h1")

    # Save cookies/storage state for later reuse.
    context.storage_state(path="cloudflare-state.json")
```

---

## 2. Reuse the Cloudflare clearance cookie

After Cloudflare passes you once, it usually sets a cookie called `cf_clearance`. You can save and reload that state.

Important: `cf_clearance` is often tied to:

- User-Agent
- IP address
- Browser fingerprint / session context

So if you change your UA or IP, the saved cookie may stop working.

Example of reusing saved state:

```python
with sync_playwright() as p:
    browser = p.chromium.launch(
        headless=False,
        args=["--disable-blink-features=AutomationControlled"],
    )

    context = browser.new_context(
        storage_state="cloudflare-state.json",
        user_agent=UA,
        viewport={"width": 1920, "height": 1080},
        locale="en-US",
        timezone_id="America/New_York",
    )

    page = context.new_page()
    add_stealth(page)

    page.goto("https://example.com")
```

If it still challenges you, solve it again and save a new state.

---

## 3. If the Turnstile checkbox appears

Cloudflare Turnstile often renders inside an iframe. You may need to click:

- The visible checkbox
- A button saying “Verify you are human”
- Or simply wait if it is a managed/invisible challenge

If the selectors above do not work, open DevTools in the Playwright browser and inspect the actual clickable element. Then update the selector accordingly.

You can also try clicking the widget area directly as a fallback:

```python
widget = page.locator("iframe[src*='turnstile']").first
box = widget.bounding_box()

if box:
    # Click near the left side where the checkbox usually is.
    page.mouse.move(box["x"] + 15, box["y"] + 15)
    page.mouse.click(box["x"] + 15, box["y"] + 15)
```

But prefer locating the actual element if possible.

---

## 4. If it keeps failing

Try these in order:

### A. Use installed Chrome instead of bundled Chromium

If you have Chrome installed:

```python
browser = p.chromium.launch(
    headless=False,
    channel="chrome",
    args=["--disable-blink-features=AutomationControlled"],
)
```

This often looks more like a normal browser.

---

### B. Use a persistent browser profile

Instead of saving `storage_state`, keep a real browser profile:

```python
context = p.chromium.launch_persistent_context(
    user_data_dir="./cf-profile",
    headless=False,
    args=["--disable-blink-features=AutomationControlled"],
)
```

This keeps cookies, localStorage, and other state across runs.

---

### C. Use a residential or mobile proxy

If you are scraping from a datacenter IP, Cloudflare may challenge you regardless of browser stealth.

Use:

- Residential proxy
- Mobile proxy
- Same exit IP for the same session
- Same User-Agent as when you solved the challenge

Do not mix different IPs/User-Agents with the same `cf_clearance` cookie.

---

### D. Use an anti-detect browser

If stock Playwright Chromium keeps failing, consider:

- Camoufox
- Undetected Chrome / Selenium alternatives
- Custom fingerprinted browsers

These are often better against Cloudflare than default Playwright.

---

### E. Use a CAPTCHA-solving service for Turnstile

Some services support Cloudflare Turnstile. The general flow is:

1. Detect the Turnstile widget in the page.
2. Screenshot it or send the site URL to the provider.
3. Get back a token or solved cookies.
4. Inject the token into the page, fill the hidden input, or reload with returned cookies.

Generic example:

```python
import base64

widget = page.locator("iframe[src*='turnstile']").first
png_b64 = base64.b64encode(widget.screenshot()).decode()

# Provider-specific API call...
token = solve_turnstile(website_url=url, screenshot=png_b64)

# Some sites use a hidden input for the Turnstile response.
page.fill("input[name='cf-turnstile-response']", token)
```

Note: provider APIs vary. Make sure the service explicitly supports Cloudflare Turnstile, not just reCAPTCHA.

---

### F. Prefer an API endpoint if possible

If you only need data, check whether the site has a JSON/API endpoint.

You can solve Cloudflare once in Playwright, then reuse cookies with `requests` or `httpx`:

```python
cookies = {c["name"]: c["value"] for c in context.cookies()}
cf_clearance = cookies.get("cf_clearance")

import requests

resp = requests.get(
    "https://example.com/api/data",
    headers={
        "User-Agent": UA,
        "Accept": "*/*",
        "Referer": "https://example.com/",
    },
    cookies=cookies,
)
```

This can reduce repeated browser challenges.

---

## 5. Common gotchas

### `HeadlessChrome` User-Agent

If your UA contains `HeadlessChrome`, Cloudflare may flag it.

Use a normal Chrome UA:

```text
Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36
```

If you use `channel="chrome"`, try to keep the UA version close to your installed Chrome version.

---

### Changing User-Agent after getting `cf_clearance`

The cookie may stop working if you change:

- User-Agent
- IP address
- Browser context fingerprint

Keep them consistent for that session.

---

### Datacenter IPs are heavily flagged

If you run Playwright on a VPS, AWS, GCP, DigitalOcean, etc., Cloudflare may challenge you more often. Residential/mobile proxies usually help.

---

### Too-fast scraping can trigger challenges

Add small delays:

```python
import random
import time

time.sleep(random.uniform(1, 3))
```

Avoid hammering the same endpoint repeatedly.

---

### If it is a real CAPTCHA puzzle, not Turnstile

If Cloudflare shows an image/puzzle CAPTCHA instead of a simple checkbox/button, Playwright alone may not be enough. You will likely need:

- Manual solving once and saving cookies
- A CAPTCHA-solving service
- An API endpoint
- A different IP/browser fingerprint

---

## Practical shortcut

For low-volume scraping, the easiest method is often:

1. Run Playwright with `headless=False`.
2. Open the page.
3. Manually solve Cloudflare once in the browser window.
4. Save storage state:

```python
context.storage_state(path="cloudflare-state.json")
```

5. Reuse that state later with the same UA/IP.

This works surprisingly well for many sites, as long as you do not change your IP or User-Agent too much and do not scrape too aggressively.