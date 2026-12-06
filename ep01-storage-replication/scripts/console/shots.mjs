// Records AWS console + Azure portal "proof" shots for Episode 1, one 1080p clip per cloud per stage.
// Called by scripts/console.sh, which sets the environment (resource names, profile and output dirs).
// Every step is best-effort: if a portal layout changed, that step is skipped and the clip still saves.
import { chromium } from 'playwright';
import { createInterface } from 'node:readline/promises';
import path from 'node:path';
import fs from 'node:fs';

const E = process.env;
const W = +(E.CONSOLE_WIDTH || 1920), H = +(E.CONSOLE_HEIGHT || 1080);
const FILE = E.DEMO_FILE || 'customer-records.txt';
const args = process.argv.slice(2);

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (m) => console.log(`  ${m}`);
const prefix = (a = '', b = '') => { let i = 0; while (i < a.length && a[i] === b[i]) i++; return a.slice(0, i).replace(/[-_]$/, ''); };

// ---------- URLs ----------
const s3 = (bucket, region, tab, extra = '') =>
  `https://${region}.console.aws.amazon.com/s3/buckets/${bucket}?region=${region}&bucketType=general&tab=${tab}${extra}`;
const TEN = E.AZ_TENANT || '';
const RG = `https://portal.azure.com/#@${TEN}/resource/subscriptions/${E.AZ_SUB}/resourceGroups/${E.AZ_RG}`;
const acct = (a, blade = 'overview') => `${RG}/providers/Microsoft.Storage/storageAccounts/${a}/${blade}`;

// ---------- helpers ----------
async function step(name, fn) {
  try { await fn(); } catch (e) { log(`skipped "${name}": ${String(e.message).split('\n')[0]}`); }
}

async function go(page, url) {
  await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.waitForLoadState('networkidle', { timeout: 20000 }).catch(() => {});
  const isLogin = (x) => /signin\.aws|\/signin|login\.microsoftonline|login\.live/.test(x);
  // Azure often bounces through login.microsoftonline.com and signs back in silently: give it time.
  for (let i = 0; i < 20 && isLogin(page.url()); i++) await sleep(1000);
  // Microsoft account pages ("Pick an account", "Stay signed in?"): click through with the saved account.
  for (let tries = 0; tries < 3 && /login\.live|login\.microsoftonline/.test(page.url()); tries++) {
    const pick = page.locator('[data-test-id], .table, [role="listitem"], button, input[type="submit"]')
      .filter({ hasText: /@hotmail\.com|@outlook\.com|@live\.com|^\s*(Yes|Continue|Next)\s*$/i }).first();
    if (!(await pick.count().catch(() => 0))) break;
    await pick.click().catch(() => {});
    for (let i = 0; i < 15 && isLogin(page.url()); i++) await sleep(1000);
  }
  const u = page.url();
  if (isLogin(u)) await page.screenshot({ path: path.join(E.CONSOLE_OUT || '.', 'login-debug.png') }).catch(() => {});
  if (isLogin(u))
    throw new Error(`Session expired (${new URL(u).host}). Run: ./scripts/console.sh login`);
  await dismiss(page);
  await page.mouse.move(W / 2, H / 2);
  await sleep(2500);
  await dismiss(page); // some pop-ups (Azure feedback) appear a few seconds later
}

// Close the pop-ups that would cover the shot: AWS cookie banner, "Try the AWS Console Mobile App",
// AWS "Region restricted" notice, Azure "Give feedback to Microsoft". Best-effort, never fails a clip.
async function dismiss(page) {
  const tryClick = async (loc) => {
    if ((await loc.count().catch(() => 0)) && (await loc.first().isVisible().catch(() => false))) {
      await loc.first().click({ timeout: 2000 }).catch(() => {}); await sleep(400);
    }
  };
  const closeIn = (text) => page.getByText(text, { exact: false })
    .locator('xpath=ancestor::*[.//button][1]').locator('button[aria-label*="lose" i], button[title*="lose" i], button[aria-label*="ismiss" i]');
  for (let i = 0; i < 2; i++) {
    await tryClick(page.getByRole('button', { name: /^Decline$/ }));               // AWS cookie banner
    await tryClick(closeIn('Try the AWS Console Mobile App'));
    await tryClick(page.getByRole('dialog').filter({ hasText: /Region .* restricted/ })
      .getByRole('button', { name: /close|dismiss/i }));
    for (const f of page.frames()) {                                                // Azure survey (may be in an iframe)
      await tryClick(f.getByText('Give feedback to Microsoft').locator('xpath=ancestor::*[.//button][1]')
        .locator('button[aria-label*="lose" i], button[title*="lose" i]'));
    }
  }
}

// Search the page and its iframes (Azure blades often live in iframes).
async function find(page, text, exact = false) {
  for (const f of page.frames()) {
    const loc = f.getByText(text, { exact }).first();
    if ((await loc.count().catch(() => 0)) && (await loc.isVisible().catch(() => false))) return loc;
  }
  throw new Error(`"${text}" not on screen`);
}
async function waitFind(page, text, ms = 20000, exact = false) {
  const end = Date.now() + ms; let err;
  while (Date.now() < end) { try { return await find(page, text, exact); } catch (e) { err = e; await sleep(700); } }
  throw err;
}
async function waitRole(page, role, name, ms = 15000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    for (const f of page.frames()) {
      const loc = f.getByRole(role, { name, exact: true }).first();
      if ((await loc.count().catch(() => 0)) && (await loc.isVisible().catch(() => false))) return loc;
    }
    await sleep(700);
  }
  throw new Error(`${role} "${name}" not on screen`);
}

// Scroll an element into view and outline it in amber for a few seconds (the "look here" moment).
async function spotlight(loc, ms = 3500) {
  await loc.scrollIntoViewIfNeeded();
  await loc.evaluate((el, ms) => {
    const s = el.style, prev = [s.outline, s.outlineOffset, s.borderRadius];
    Object.assign(s, { outline: '3px solid #f59e0b', outlineOffset: '4px', borderRadius: '4px' });
    setTimeout(() => { [s.outline, s.outlineOffset, s.borderRadius] = prev; }, ms);
  }, ms);
  await sleep(ms);
}
const show = async (page, text, ms) => spotlight(await waitFind(page, text, ms));
async function click(page, text, exact = false) {
  const l = await waitFind(page, text, 15000, exact);
  await l.scrollIntoViewIfNeeded(); await sleep(500); await l.click(); await sleep(2000);
}
async function rowCheckbox(page, text) {
  for (const f of page.frames()) {
    const cb = f.getByRole('row').filter({ hasText: text }).first().getByRole('checkbox').first();
    if ((await cb.count().catch(() => 0)) && (await cb.isVisible().catch(() => false))) { await cb.click(); await sleep(1000); return; }
  }
  throw new Error(`no checkbox row for "${text}"`);
}
async function slowScroll(page, px = 500) { for (let i = 0; i < px; i += 40) { await page.mouse.wheel(0, 40); await sleep(45); } await sleep(1200); }
async function entraAuth(page) { // shared keys are off, so the portal must use your Entra sign-in for blob data
  await step('switch portal to Entra auth', async () => { await (await find(page, 'Switch to Microsoft Entra user account')).click(); await sleep(3500); });
}
async function openContainer(page, account) {
  await go(page, acct(account, 'containersList'));
  await entraAuth(page);
  await click(page, E.CT, true);
  await entraAuth(page);
}
async function azMenu(page, item) { // left resource menu; expand its group if collapsed
  try { await click(page, item, true); }
  catch { await step('expand Data management', () => click(page, 'Data management', true)); await click(page, item, true); }
}

// ---------- shots: one function per cloud per stage ----------
const STAGES = {
  build: {
    aws: async (p) => {
      await go(p, 'https://ca-central-1.console.aws.amazon.com/s3/buckets?region=ca-central-1');
      await step('filter buckets', async () => { const box = p.getByPlaceholder(/find buckets/i).first(); await box.click(); await box.pressSequentially(prefix(E.AWS_P, E.AWS_R), { delay: 70 }); await sleep(2500); });
      await step('primary bucket', () => show(p, E.AWS_P));
      await step('replica bucket', () => show(p, E.AWS_R));
    },
    azure: async (p) => {
      await go(p, `${RG}/overview`);
      await sleep(3000);
      await step('primary account', () => show(p, E.AZ_P));
      await step('replica account', () => show(p, E.AZ_R));
    },
  },
  replicate: {
    aws: async (p) => {
      await go(p, s3(E.AWS_R, 'ca-west-1', 'objects'));
      await step('file in Calgary replica', () => show(p, FILE, 30000));
    },
    azure: async (p) => {
      await step('open replica container', () => openContainer(p, E.AZ_R));
      await step('file in Quebec replica', () => show(p, FILE, 30000));
    },
  },
  protect: {
    aws: async (p) => {
      await go(p, s3(E.AWS_P, 'ca-central-1', 'management'));
      await step('replication rule', () => show(p, 'Replication rules'));
      await step('rule targets replica', () => show(p, E.AWS_R));
      await go(p, s3(E.AWS_R, 'ca-west-1', 'properties'));
      await step('Object Lock', () => show(p, 'Object Lock', 30000));
      await step('retention mode', () => show(p, /governance|compliance/i));
    },
    azure: async (p) => {
      await go(p, acct(E.AZ_P));
      await step('object replication policy', async () => { await azMenu(p, 'Object replication'); await show(p, E.AZ_R); });
      await go(p, acct(E.AZ_R));
      await step('data protection blade', () => azMenu(p, 'Data protection'));
      await step('immutability setting', () => show(p, /immutability/i));
      await slowScroll(p, 300);
    },
  },
  attack: {
    aws: async (p) => {
      await go(p, s3(E.AWS_R, 'ca-west-1', 'objects'));
      await step('show versions', () => click(p, 'Show versions'));
      await step('select locked version', () => rowCheckbox(p, FILE));
      await step('delete', async () => (await waitRole(p, 'button', 'Delete')).click());
      await step('confirm permanent delete', async () => { await sleep(1500); await p.getByPlaceholder(/permanently delete/i).first().pressSequentially('permanently delete', { delay: 60 }); await sleep(800); (await waitRole(p, 'button', 'Delete objects')).click(); });
      await sleep(4000);
      await step('blocked result', () => show(p, /failed|access denied/i, 20000));
      if (await find(p, /successfully deleted/i).then(() => true, () => false))
        log('WARNING: the AWS console deleted the locked version (it bypassed GOVERNANCE). Use the terminal clip for this moment.');
      await sleep(3000);
    },
    azure: async (p) => {
      await step('open replica container', () => openContainer(p, E.AZ_R));
      await step('select blob', () => rowCheckbox(p, FILE));
      await step('delete', async () => (await waitRole(p, 'button', 'Delete')).click());
      await step('confirm', async () => { await sleep(1500); for (const n of ['Delete', 'OK']) { try { await (await waitRole(p, 'button', n, 4000)).click(); break; } catch { /* try next */ } } });
      await sleep(4000);
      await step('blocked result', () => show(p, /fail|not permitted|immutab/i, 20000));
      await sleep(3000);
    },
  },
  recover: {
    aws: async (p) => {
      await go(p, s3(E.AWS_P, 'ca-central-1', 'objects'));
      await step('file back on primary', () => show(p, FILE));
      await step('show versions', () => click(p, 'Show versions'));
      await step('version history', () => show(p, /delete marker|version id/i));
    },
    azure: async (p) => {
      await step('open primary container', () => openContainer(p, E.AZ_P));
      await step('file back on primary', () => show(p, FILE));
      await step('open blob', () => click(p, FILE, true));
      await step('versions tab', async () => { await click(p, 'Versions', true); await sleep(3000); });
    },
  },
  // Episode 0 (account setup): pages that need no deployed lab.
  ep00: {
    aws: async (p) => {
      await go(p, 'https://us-east-1.console.aws.amazon.com/billing/home#/budgets');
      await sleep(7000); await slowScroll(p, 300);
      await go(p, 'https://us-east-1.console.aws.amazon.com/iam/home#/users');
      await sleep(6000);
    },
    azure: async (p) => {
      await go(p, `https://portal.azure.com/#@${TEN}/view/Microsoft_Azure_Billing/SubscriptionsBladeV2`);
      await sleep(8000);
      await go(p, `https://portal.azure.com/#@${TEN}/view/Microsoft_Azure_CostManagement/Menu/~/budgets/scope/${encodeURIComponent(`/subscriptions/${E.AZ_SUB}`)}`);
      await sleep(8000);
    },
  },
  cost: {
    aws: async (p) => {
      await go(p, 'https://us-east-1.console.aws.amazon.com/costmanagement/home#/cost-explorer');
      await sleep(8000); await slowScroll(p, 400);
    },
    azure: async (p) => {
      await go(p, `https://portal.azure.com/#@${TEN}/view/Microsoft_Azure_CostManagement/Menu/~/costanalysis/scope/${encodeURIComponent(`/subscriptions/${E.AZ_SUB}`)}`);
      await sleep(10000);
    },
  },
};

// ---------- main ----------
const launch = (record) => chromium.launchPersistentContext(E.CONSOLE_PROFILE, {
  channel: 'chrome', headless: false,
  viewport: { width: W, height: H },
  args: [`--window-size=${W},${H}`],
  ignoreDefaultArgs: ['--enable-automation'],
  ...(record ? { recordVideo: { dir: E.CONSOLE_OUT, size: { width: W, height: H } } } : {}),
});

// Saved sign-in. Microsoft keeps its sign-in in *session* cookies, which Chrome drops every time the
// window closes. So after login we save every cookie (session ones too) and put them back on each launch.
const STATE = path.join(E.CONSOLE_PROFILE, 'signin-state.json');
async function restoreSignin(ctx) {
  if (!fs.existsSync(STATE)) return;
  const { cookies = [] } = JSON.parse(fs.readFileSync(STATE, 'utf8'));
  await ctx.addCookies(cookies.map(({ expires, ...c }) => (expires > 0 ? { ...c, expires } : c))).catch(() => {});
}
async function saveSignin(ctx) {
  fs.writeFileSync(STATE, JSON.stringify(await ctx.storageState()), { mode: 0o600 });
}
async function signedIn(page, url) {
  try { await go(page, url); return true; } catch { return false; }
}

if (args[0] === 'check') { // both consoles signed in? (film.sh runs this before building anything)
  const ctx = await launch(false); await restoreSignin(ctx);
  const page = ctx.pages()[0] || (await ctx.newPage());
  const aws = await signedIn(page, 'https://console.aws.amazon.com/console/home');
  const az = await signedIn(page, 'https://portal.azure.com/');
  if (aws && az) await saveSignin(ctx);
  await ctx.close();
  console.log(`==> console sign-in: AWS ${aws ? 'OK' : 'EXPIRED'}, Azure ${az ? 'OK' : 'EXPIRED'}`);
  process.exit(aws && az ? 0 : 1);
}

if (args[0] === 'login') {
  const ctx = await launch(false);
  const aws = ctx.pages()[0] || (await ctx.newPage());
  await aws.goto('https://console.aws.amazon.com/');
  await (await ctx.newPage()).goto('https://portal.azure.com/');
  const rl = createInterface({ input: process.stdin, output: process.stdout });
  await rl.question('Sign in to AWS (tab 1) and Azure (tab 2) in the Chrome window, decline optional cookies, then press Enter here... ');
  rl.close();
  await saveSignin(ctx);
  const page = await ctx.newPage();
  const okAws = await signedIn(page, 'https://console.aws.amazon.com/console/home');
  const okAz = await signedIn(page, 'https://portal.azure.com/');
  if (okAws && okAz) await saveSignin(ctx);
  await ctx.close();
  console.log(`==> Sign-in check: AWS ${okAws ? 'OK' : 'NOT signed in'}, Azure ${okAz ? 'OK' : 'NOT signed in'}`);
  console.log(okAws && okAz ? '==> Saved. Good for several hours: run this again on filming day.' : '==> Run ./scripts/console.sh login again and finish signing in on the tab that failed.');
  process.exit(okAws && okAz ? 0 : 1);
}

const unknown = args.filter((s) => !STAGES[s]);
if (unknown.length) { console.error(`Unknown stage(s): ${unknown.join(', ')}. Use: ${Object.keys(STAGES).join(' ')}`); process.exit(1); }
if (args.some((s) => !['cost', 'ep00'].includes(s)) && !E.AWS_P) { console.error('No deployed resources found. Run ./scripts/up.sh first.'); process.exit(1); }

const ctx = await launch(true);
await restoreSignin(ctx);
for (const p of ctx.pages()) { await p.close(); await p.video()?.delete().catch(() => {}); } // the startup tab would be an empty clip
let failed = false;
for (const stage of args) {
  for (const cloud of ['aws', 'azure']) {
    console.log(`==> console: ${stage} (${cloud})`);
    const page = await ctx.newPage();
    try { await STAGES[stage][cloud](page); await sleep(1500); }
    catch (e) { failed = true; log(`clip incomplete: ${String(e.message).split('\n')[0]}`); }
    await page.close();
    await page.video().saveAs(path.join(E.CONSOLE_OUT, `${stage}-${cloud}.webm`));
    await page.video().delete();
  }
}
if (!failed) await saveSignin(ctx).catch(() => {}); // keep the sign-in fresh for the next run
await ctx.close();
process.exit(failed ? 2 : 0);
