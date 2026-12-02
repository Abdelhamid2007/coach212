// Tableau de bord du propriétaire de Coach212 : utilisateurs, usage, coût de l'IA, paiements et
// blocage de comptes. Réservé aux comptes administrateurs (is_admin ou ADMIN_EMAILS).
import { Hono } from 'hono';
import { aiPlanState, aiPrices } from './ai_plan';
import { AI_MODEL_CHOICES, budgetFrom, DEFAULT_MONTHLY_CAP_DH, microsToDh, modelFor, monthOf } from './ai_usage';
import { readSettings } from './platform';
import { hashPassword, verifyPassword } from './crypto';
import { validEmail, validPassword } from './credentials';
import { deleteAccount } from './account';

type Db = D1Database;

export const BLOCKED_MESSAGE = "Ce compte est suspendu. Contacte l'équipe Coach212 si tu penses que c'est une erreur.";

const dayIso = (d: Date) => d.toISOString().slice(0, 10);
function daysBack(n: number, today = new Date()) {
  const out: string[] = [];
  for (let i = n - 1; i >= 0; i--) {
    const d = new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth(), today.getUTCDate() - i));
    out.push(dayIso(d));
  }
  return out;
}
const round = (n: number, p = 2) => Math.round(n * 10 ** p) / 10 ** p;

export type UserStatus = 'trial' | 'paid' | 'expired' | 'blocked' | 'coach' | 'admin';

/** Statut d'un client pour le tableau de bord. */
export function userStatus(u: any, today: string): UserStatus {
  if (u.blocked_at) return 'blocked';
  if (u.role === 'coach') return 'coach';
  const s = aiPlanState(u, today);
  if (s.paid) return 'paid';
  return s.active ? 'trial' : 'expired';
}

/** Commandes Coach IA réellement payées (hors paiements de test). */
const PAID_ORDER = "o.plan='ia' AND o.status='paid' AND COALESCE(o.mode,'')<>'test' AND o.id NOT LIKE 'cs\\_test\\_%' ESCAPE '\\'";

async function all<T = any>(db: Db, sql: string, ...args: unknown[]): Promise<T[]> {
  return (await db.prepare(sql).bind(...args).all<T>()).results;
}

export async function ownerSummary(db: Db, days: number, now = new Date(), envModel?: string) {
  const today = dayIso(now);
  const settings = await readSettings(db);
  const budget = budgetFrom(settings);
  const prices = aiPrices(settings);
  const range = daysBack(days, now);
  const from = range[0];
  const month = monthOf(now);

  const users = await all(db, `SELECT id, role, created_at, ai_trial_start, ai_paid_until, bonus_days, coach_id, blocked_at, lang, is_admin
    FROM users WHERE deleted_at IS NULL`);
  // Les comptes propriétaires ne comptent pas comme clients.
  const clients = users.filter((u) => u.role === 'client' && !u.is_admin);
  const counts = { trial: 0, paid: 0, expired: 0, blocked: 0 } as Record<string, number>;
  for (const u of clients) counts[userStatus(u, today)] = (counts[userStatus(u, today)] ?? 0) + 1;

  const active = async (since: string) =>
    Number((await db.prepare(`SELECT COUNT(DISTINCT user_id) AS n FROM records WHERE substr(updated_at,1,10) >= ?`).bind(since).first<any>())?.n ?? 0);
  const dau = await active(today);
  const wau = await active(daysBack(7, now)[0]);
  const mau = await active(daysBack(30, now)[0]);

  // Revenu : commandes Coach IA payées (hors tests), en dirhams.
  const orders = await all(db, `SELECT o.amount_cents, o.months, substr(COALESCE(o.completed_at,o.created_at),1,10) AS d
    FROM coach_plan_orders o WHERE ${PAID_ORDER}`);
  const revenueTotal = orders.reduce((s, o) => s + o.amount_cents / 100, 0);
  const revenuePeriod = orders.filter((o) => o.d >= from).reduce((s, o) => s + o.amount_cents / 100, 0);
  // Revenu mensuel récurrent : chaque abonné payant compte pour son prix ramené au mois.
  const lastOrder = await all(db, `SELECT o.coach_id, o.months FROM coach_plan_orders o WHERE ${PAID_ORDER}
    AND COALESCE(o.completed_at,o.created_at) = (SELECT MAX(COALESCE(p.completed_at,p.created_at)) FROM coach_plan_orders p WHERE p.coach_id=o.coach_id AND p.plan='ia' AND p.status='paid')`);
  const monthsOf = new Map(lastOrder.map((o) => [o.coach_id, Number(o.months)]));
  const mrr = clients.filter((u) => userStatus(u, today) === 'paid')
    .reduce((s, u) => s + (monthsOf.get(u.id) === 12 ? prices.year / 12 : prices.month), 0);

  // Coût de l'IA.
  const aiDays = await all(db, `SELECT day, kind, COUNT(*) AS calls, SUM(cost_micros) AS micros, SUM(input_tokens) AS tin, SUM(output_tokens) AS tout
    FROM ai_usage WHERE day >= ? GROUP BY day, kind`, from);
  const aiMonth = await all(db, `SELECT a.user_id, SUM(a.cost_micros) AS micros, COUNT(*) AS calls, u.name, u.email
    FROM ai_usage a LEFT JOIN users u ON u.id=a.user_id WHERE substr(a.day,1,7)=? GROUP BY a.user_id ORDER BY micros DESC`, month);
  const aiMonthDh = aiMonth.reduce((s, r) => s + microsToDh(Number(r.micros), budget), 0);
  const aiPeriodDh = aiDays.reduce((s, r) => s + microsToDh(Number(r.micros), budget), 0);
  const byKind: Record<string, { calls: number; costDh: number; inputTokens: number; outputTokens: number }> = {};
  for (const k of ['chat', 'photo', 'coach']) byKind[k] = { calls: 0, costDh: 0, inputTokens: 0, outputTokens: 0 };
  for (const r of aiDays) {
    const b = (byKind[r.kind] ??= { calls: 0, costDh: 0, inputTokens: 0, outputTokens: 0 });
    b.calls += Number(r.calls); b.costDh += microsToDh(Number(r.micros), budget);
    b.inputTokens += Number(r.tin); b.outputTokens += Number(r.tout);
  }
  for (const b of Object.values(byKind)) b.costDh = round(b.costDh);

  // Séries par jour.
  const signups = new Map<string, number>();
  for (const u of clients) { const d = String(u.created_at).slice(0, 10); if (d >= from) signups.set(d, (signups.get(d) ?? 0) + 1); }
  const activeRows = await all(db, `SELECT substr(updated_at,1,10) AS d, COUNT(DISTINCT user_id) AS n FROM records WHERE substr(updated_at,1,10) >= ? GROUP BY d`, from);
  const activeMap = new Map(activeRows.map((r) => [r.d, Number(r.n)]));
  const revMap = new Map<string, number>();
  for (const o of orders) if (o.d >= from) revMap.set(o.d, (revMap.get(o.d) ?? 0) + o.amount_cents / 100);
  const aiMap = new Map<string, Record<string, number>>();
  for (const r of aiDays) {
    const m = aiMap.get(r.day) ?? {};
    m[r.kind] = (m[r.kind] ?? 0) + microsToDh(Number(r.micros), budget);
    aiMap.set(r.day, m);
  }
  const series = range.map((d) => {
    const ai = aiMap.get(d) ?? {};
    return {
      day: d, signups: signups.get(d) ?? 0, active: activeMap.get(d) ?? 0, revenueDh: round(revMap.get(d) ?? 0),
      aiChatDh: round(ai.chat ?? 0, 3), aiPhotoDh: round(ai.photo ?? 0, 3), aiCoachDh: round(ai.coach ?? 0, 3),
    };
  });

  const paidCount = counts.paid ?? 0;
  const langs: Record<string, number> = {};
  for (const u of clients) langs[u.lang || 'fr'] = (langs[u.lang || 'fr'] ?? 0) + 1;
  const onboarded = Number((await db.prepare(`SELECT COUNT(DISTINCT p.user_id) AS n FROM profiles p JOIN users u ON u.id=p.user_id WHERE u.role='client' AND u.deleted_at IS NULL`).first<any>().catch(() => null))?.n ?? 0);
  const everPaid = new Set(lastOrder.map((o) => o.coach_id)).size;
  const resets = Number((await db.prepare(`SELECT COUNT(*) AS n FROM password_resets WHERE requested_at IS NOT NULL`).first<any>().catch(() => null))?.n ?? 0);

  return {
    today, days, month,
    budget: { capDh: budget.capDh, usdMad: budget.usdMad, defaultCapDh: DEFAULT_MONTHLY_CAP_DH },
    models: { choices: AI_MODEL_CHOICES, chat: modelFor(settings, 'chat'), photo: modelFor(settings, 'photo'), coach: modelFor(settings, 'coach', envModel) },
    prices,
    kpis: {
      clients: clients.length, newClients: [...signups.values()].reduce((a, b) => a + b, 0),
      dau, wau, mau,
      trial: counts.trial ?? 0, paid: paidCount, expired: counts.expired ?? 0, blocked: counts.blocked ?? 0,
      coaches: users.filter((u) => u.role === 'coach').length,
      mrrDh: round(mrr), revenuePeriodDh: round(revenuePeriod), revenueTotalDh: round(revenueTotal),
      aiCostPeriodDh: round(aiPeriodDh), aiCostMonthDh: round(aiMonthDh),
      aiCostPerPaidDh: paidCount ? round(aiMonthDh / paidCount) : 0,
      conversionPct: clients.length ? round((everPaid / clients.length) * 100, 1) : 0,
      usersOverCap: aiMonth.filter((r) => microsToDh(Number(r.micros), budget) >= budget.capDh).length,
      usersNearCap: aiMonth.filter((r) => { const v = microsToDh(Number(r.micros), budget); return v >= budget.capDh * 0.8 && v < budget.capDh; }).length,
      passwordRequests: resets,
    },
    funnel: [
      { step: 'signup', n: clients.length },
      { step: 'onboarded', n: onboarded },
      { step: 'active30', n: mau },
      { step: 'paid', n: everPaid },
    ],
    aiByKind: byKind,
    topAiUsers: aiMonth.slice(0, 10).map((r) => ({
      id: r.user_id, name: r.name ?? '?', email: r.email ?? '', calls: Number(r.calls),
      costDh: round(microsToDh(Number(r.micros), budget)), capPct: round((microsToDh(Number(r.micros), budget) / budget.capDh) * 100, 0),
    })),
    statusSplit: counts,
    langs,
    series,
  };
}

export async function ownerUsers(db: Db, opts: { q?: string; status?: string; page?: number }, now = new Date()) {
  const today = dayIso(now);
  const budget = budgetFrom(await readSettings(db));
  const q = `%${(opts.q ?? '').trim().toLowerCase()}%`;
  const rows = await all(db, `SELECT u.id, u.name, u.email, u.role, u.created_at, u.ai_trial_start, u.ai_paid_until, u.bonus_days, u.coach_id,
      u.blocked_at, u.blocked_reason, u.lang, u.is_admin,
      (SELECT MAX(updated_at) FROM records r WHERE r.user_id=u.id) AS last_active,
      (SELECT COALESCE(SUM(cost_micros),0) FROM ai_usage a WHERE a.user_id=u.id AND substr(a.day,1,7)=?) AS ai_micros
    FROM users u WHERE u.deleted_at IS NULL AND (lower(u.name) LIKE ? OR lower(u.email) LIKE ?)
    ORDER BY u.created_at DESC`, monthOf(now), q, q);
  const list = rows.map((u) => ({
    id: u.id, name: u.name, email: u.email, role: u.role, createdAt: u.created_at, lastActive: u.last_active,
    status: u.is_admin ? 'admin' : userStatus(u, today), lang: u.lang || 'fr',
    accessUntil: u.role === 'client' ? aiPlanState(u, today).accessUntil : null,
    aiCostMonthDh: round(microsToDh(Number(u.ai_micros), budget)),
    blockedReason: u.blocked_reason ?? null,
  })).filter((u) => !opts.status || u.status === opts.status);
  const page = Math.max(0, opts.page ?? 0);
  return { total: list.length, page, pageSize: 50, users: list.slice(page * 50, page * 50 + 50), capDh: budget.capDh };
}

export async function ownerUserDetail(db: Db, id: string, now = new Date()) {
  const today = dayIso(now);
  const budget = budgetFrom(await readSettings(db));
  const u = await db.prepare(`SELECT id, name, email, role, created_at, ai_trial_start, ai_paid_until, bonus_days, coach_id, blocked_at, blocked_reason, lang, is_admin
    FROM users WHERE id=? AND deleted_at IS NULL`).bind(id).first<any>();
  if (!u) return null;
  const range = daysBack(30, now);
  const ai = await all(db, `SELECT day, kind, COUNT(*) AS calls, SUM(cost_micros) AS micros FROM ai_usage WHERE user_id=? AND day >= ? GROUP BY day, kind`, id, range[0]);
  const aiMap = new Map<string, number>();
  for (const r of ai) aiMap.set(r.day, (aiMap.get(r.day) ?? 0) + microsToDh(Number(r.micros), budget));
  const kinds = await all(db, `SELECT kind, COUNT(*) AS n FROM records WHERE user_id=? AND substr(updated_at,1,10) >= ? GROUP BY kind`, id, range[0]);
  const orders = await all(db, `SELECT id, provider, months, amount_cents, status, mode, created_at, completed_at, paid_until FROM coach_plan_orders WHERE coach_id=? ORDER BY created_at DESC LIMIT 50`, id);
  const monthMicros = Number((await db.prepare("SELECT COALESCE(SUM(cost_micros),0) AS s FROM ai_usage WHERE user_id=? AND substr(day,1,7)=?").bind(id, monthOf(now)).first<any>())?.s ?? 0);
  const plan = u.role === 'client' ? aiPlanState(u, today) : null;
  return {
    id: u.id, name: u.name, email: u.email, role: u.role, createdAt: u.created_at, lang: u.lang || 'fr',
    status: u.is_admin ? 'admin' : userStatus(u, today), isAdmin: !!u.is_admin,
    blockedAt: u.blocked_at, blockedReason: u.blocked_reason,
    plan: plan && { trialUntil: plan.trialUntil, paidUntil: plan.paidUntil, accessUntil: plan.accessUntil, active: plan.active, paid: plan.paid },
    ai: {
      monthCostDh: round(microsToDh(monthMicros, budget)), capDh: budget.capDh,
      byKind: Object.fromEntries(['chat', 'photo', 'coach'].map((k) => [k, ai.filter((r) => r.kind === k).reduce((s, r) => s + Number(r.calls), 0)])),
      series: range.map((d) => ({ day: d, costDh: round(aiMap.get(d) ?? 0, 3) })),
    },
    activity: Object.fromEntries(kinds.map((k) => [k.kind, Number(k.n)])),
    orders: orders.map((o) => ({ id: o.id, provider: o.provider, months: o.months, amountDh: o.amount_cents / 100, status: o.status, test: o.mode === 'test' || String(o.id).startsWith('cs_test_'), createdAt: o.created_at, completedAt: o.completed_at, paidUntil: o.paid_until })),
  };
}

export async function ownerPayments(db: Db, page = 0) {
  const rows = await all(db, `SELECT o.id, o.provider, o.plan, o.months, o.amount_cents, o.status, o.mode, o.error, o.created_at, o.completed_at, u.name, u.email, u.id AS uid
    FROM coach_plan_orders o LEFT JOIN users u ON u.id=o.coach_id ORDER BY o.created_at DESC LIMIT 51 OFFSET ?`, page * 50);
  return {
    page, more: rows.length > 50,
    payments: rows.slice(0, 50).map((o) => ({
      id: o.id, provider: o.provider, plan: o.plan, months: o.months, amountDh: o.amount_cents / 100, status: o.status,
      test: o.mode === 'test' || String(o.id).startsWith('cs_test_'), error: o.error, createdAt: o.created_at, completedAt: o.completed_at,
      user: { id: o.uid, name: o.name ?? '?', email: o.email ?? '' },
    })),
  };
}

/** Emails des propriétaires déclarés dans le Worker (variable ADMIN_EMAILS), en minuscules. */
export function adminEmails(env: { ADMIN_EMAILS?: string }): string[] {
  return String(env.ADMIN_EMAILS || '').toLowerCase().split(',').map((s) => s.trim()).filter(Boolean);
}

/** Comptes propriétaires et fondateurs : is_admin, email dans ADMIN_EMAILS, ou coach à l'offre « fondateur ». */
export async function ownerAccounts(db: Db, emails: string[], me: string) {
  const rows = await all(db, `SELECT u.id, u.name, u.email, u.role, u.created_at, u.is_admin, co.plan,
      (SELECT MAX(updated_at) FROM records r WHERE r.user_id=u.id) AS last_active
    FROM users u LEFT JOIN coaches co ON co.user_id=u.id
    WHERE u.deleted_at IS NULL AND (u.is_admin=1 OR co.plan='fondateur'${emails.length ? ` OR lower(u.email) IN (${emails.map(() => '?').join(',')})` : ''})
    ORDER BY u.created_at`, ...emails);
  return rows.map((u) => ({
    id: u.id, name: u.name, email: u.email, role: u.role, createdAt: u.created_at, lastActive: u.last_active,
    isAdmin: !!u.is_admin, inAdminList: emails.includes(String(u.email).toLowerCase()), founderPlan: u.plan === 'fondateur', isMe: u.id === me,
  }));
}

/**
 * Connexion au tableau de bord isolé (page /admin du site), sans passer par l'app.
 * Seuls les emails de ADMIN_EMAILS (ou un compte déjà is_admin) entrent. Un email de la liste
 * sans compte peut créer le sien ici. Le compte reçoit is_admin=1 : il reste propriétaire
 * (badge « Fondateur · Admin » dans l'app) même si son email change.
 */
export function ownerPublicRoutes(issue: (c: any, u: any) => Promise<any>) {
  const r = new Hono<{ Bindings: any; Variables: any }>();
  const denied = (c: any) => c.json({ error: 'Accès réservé au propriétaire de Coach212' }, 403);

  r.post('/admin/auth/login', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const email = String(b?.email || '').toLowerCase().trim();
    const u = await c.env.DB.prepare('SELECT * FROM users WHERE email=? AND deleted_at IS NULL').bind(email).first();
    if (!u || !(await verifyPassword(String(b?.password || ''), u.pass_hash))) return c.json({ error: 'Email ou mot de passe incorrect' }, 401);
    if (!u.is_admin && !adminEmails(c.env).includes(email)) return denied(c);
    if (!u.is_admin) await c.env.DB.prepare('UPDATE users SET is_admin=1 WHERE id=?').bind(u.id).run();
    return c.json(await issue(c, u));
  });

  r.post('/admin/auth/register', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const email = String(b?.email || '').toLowerCase().trim();
    if (!validEmail(email) || !validPassword(b?.password) || !String(b?.name || '').trim()) return c.json({ error: 'Email, nom ou mot de passe (8 caractères min.) invalide' }, 400);
    if (!adminEmails(c.env).includes(email)) return c.json({ error: "Cet email n'est pas dans la liste des propriétaires (ADMIN_EMAILS du Worker)." }, 403);
    const id = crypto.randomUUID();
    const name = String(b.name).trim().slice(0, 100);
    try {
      await c.env.DB.prepare(`INSERT INTO users (id,email,name,pass_hash,role,coach_mode,is_admin) VALUES (?,?,?,?,'client','ia',1)`)
        .bind(id, email, name, await hashPassword(b.password)).run();
    } catch {
      return c.json({ error: 'Un compte existe déjà avec cet email : connecte-toi avec son mot de passe.' }, 409);
    }
    return c.json(await issue(c, { id, role: 'client', coach_id: null, name, email }));
  });
  return r;
}

export function ownerRoutes(isAdmin: (c: any, uid: string) => Promise<boolean>) {
  const r = new Hono<{ Bindings: any; Variables: any }>();
  const adminOnly = async (c: any, next: () => Promise<void>) => {
    if (!(await isAdmin(c, c.get('user').sub))) return c.json({ error: 'Réservé au propriétaire de Coach212' }, 403);
    await next();
  };
  r.use('/admin/owner/*', adminOnly);

  r.get('/admin/owner/summary', async (c) => {
    const days = Math.min(365, Math.max(7, Number(c.req.query('days')) || 30));
    return c.json(await ownerSummary(c.env.DB, days, new Date(), c.env.AI_MODEL));
  });
  r.get('/admin/owner/users', async (c) => c.json(await ownerUsers(c.env.DB, {
    q: c.req.query('q') ?? '', status: c.req.query('status') || undefined, page: Number(c.req.query('page')) || 0,
  })));
  r.get('/admin/owner/users/:id', async (c) => {
    const d = await ownerUserDetail(c.env.DB, c.req.param('id'));
    return d ? c.json(d) : c.json({ error: 'Utilisateur introuvable' }, 404);
  });
  r.post('/admin/owner/users/:id/block', async (c) => {
    const id = c.req.param('id');
    if (id === c.get('user').sub) return c.json({ error: 'Tu ne peux pas bloquer ton propre compte.' }, 400);
    if (await isAdmin(c, id)) return c.json({ error: 'Un compte administrateur ne peut pas être bloqué.' }, 400);
    const b = await c.req.json<any>().catch(() => ({}));
    const reason = String(b?.reason ?? '').trim().slice(0, 300) || null;
    const res = await c.env.DB.prepare(`UPDATE users SET blocked_at=datetime('now'), blocked_reason=? WHERE id=? AND deleted_at IS NULL`).bind(reason, id).run();
    if (!res.meta?.changes) return c.json({ error: 'Utilisateur introuvable' }, 404);
    return c.json({ ok: true });
  });
  r.post('/admin/owner/users/:id/unblock', async (c) => {
    await c.env.DB.prepare('UPDATE users SET blocked_at=NULL, blocked_reason=NULL WHERE id=?').bind(c.req.param('id')).run();
    return c.json({ ok: true });
  });
  // Comptes propriétaires et fondateurs (pour repérer un ancien compte à supprimer).
  r.get('/admin/owner/admins', async (c) => c.json({ accounts: await ownerAccounts(c.env.DB, adminEmails(c.env), c.get('user').sub) }));
  // Suppression définitive d'un compte, confirmée en retapant son email. Jamais son propre compte.
  r.delete('/admin/owner/users/:id', async (c) => {
    const id = c.req.param('id');
    if (id === c.get('user').sub) return c.json({ error: 'Tu ne peux pas supprimer ton propre compte ici.' }, 400);
    const u = await c.env.DB.prepare('SELECT email FROM users WHERE id=? AND deleted_at IS NULL').bind(id).first();
    if (!u) return c.json({ error: 'Utilisateur introuvable' }, 404);
    const b = await c.req.json<any>().catch(() => ({}));
    if (String(b?.confirmEmail || '').toLowerCase().trim() !== String(u.email).toLowerCase()) {
      return c.json({ error: "Pour confirmer, retape exactement l'email du compte à supprimer." }, 400);
    }
    const done = await deleteAccount(c.env, id);
    if (!done) return c.json({ error: 'Utilisateur introuvable' }, 404);
    return c.json({ ok: true, ...done, stillInAdminList: adminEmails(c.env).includes(String(u.email).toLowerCase()) });
  });
  r.get('/admin/owner/payments', async (c) => c.json(await ownerPayments(c.env.DB, Number(c.req.query('page')) || 0)));
  r.put('/admin/owner/ai-budget', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const cap = Number(b?.capDh), fx = Number(b?.usdMad);
    if (!(cap >= 1 && cap <= 1000)) return c.json({ error: 'Plafond : entre 1 et 1 000 DH par client et par mois' }, 400);
    if (!(fx >= 5 && fx <= 20)) return c.json({ error: 'Taux de change USD → MAD : entre 5 et 20' }, 400);
    await c.env.DB.batch([
      ['ai_monthly_cap_dh', String(cap)], ['usd_mad', String(fx)],
    ].map(([k, v]) => c.env.DB.prepare(`INSERT INTO platform_settings (key,value,updated_at) VALUES (?,?,datetime('now'))
      ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at`).bind(k, v)));
    return c.json({ ok: true, capDh: cap, usdMad: fx });
  });
  r.put('/admin/owner/ai-models', async (c) => {
    const b = await c.req.json<any>().catch(() => ({}));
    const rows: [string, string][] = [];
    for (const k of ['chat', 'photo', 'coach']) {
      const v = b?.[k];
      if (v == null) continue;
      if (!(AI_MODEL_CHOICES as readonly string[]).includes(v)) return c.json({ error: `Modèle inconnu : ${v}` }, 400);
      rows.push([`ai_model_${k}`, v]);
    }
    if (rows.length) await c.env.DB.batch(rows.map(([k, v]) => c.env.DB.prepare(`INSERT INTO platform_settings (key,value,updated_at) VALUES (?,?,datetime('now'))
      ON CONFLICT(key) DO UPDATE SET value=excluded.value, updated_at=excluded.updated_at`).bind(k, v)));
    const settings = await readSettings(c.env.DB);
    return c.json({ chat: modelFor(settings, 'chat'), photo: modelFor(settings, 'photo'), coach: modelFor(settings, 'coach', c.env.AI_MODEL) });
  });
  return r;
}
