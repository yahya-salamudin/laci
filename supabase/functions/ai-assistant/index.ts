import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

type JsonMap = Record<string, unknown>;
type ProfileNameMap = Map<string, string>;
type SavingsCadence = "none" | "daily" | "weekly" | "monthly";
type TransactionType = "income" | "expense" | "transfer";
type DateFilterPreset = "all" | "today" | "last7Days" | "thisMonth" | "custom";
type FileFormat = "csv" | "md" | "txt" | "json";
type ExportDataset =
  | "transactions"
  | "cash_summary"
  | "savings_goals"
  | "savings_entries"
  | "full_report"
  | "custom_text";

interface DateParts {
  year: number;
  month: number; // 1..12
  day: number; // 1..31
}

interface WalletRow {
  id: string;
  name: string;
  initial_balance: number;
  target_amount: number | null;
  target_date: string | null;
  savings_cadence: SavingsCadence;
  planned_amount: number | null;
  anchor_day: number | null;
  is_active: boolean;
  inactive_reason: string | null;
  completed_at: string | null;
  deactivated_at: string | null;
}

interface SplitRow {
  wallet_id: string;
  amount: number;
}

interface TransactionRow {
  id: string;
  type: TransactionType;
  target_wallet_id: string | null;
  category: string;
  note: string;
  source: string;
  raw_text: string | null;
  created_at: string;
  splits: SplitRow[];
}

interface SavingsGoalRow {
  id: string;
  workspace_id: string;
  name: string;
  target_amount: number;
  initial_amount: number;
  target_date: string | null;
  cadence: SavingsCadence;
  planned_amount: number | null;
  anchor_day: number | null;
  note: string;
  is_active: boolean;
  inactive_reason: string | null;
  completed_at: string | null;
  deactivated_at: string | null;
  created_by: string | null;
  created_at: string;
  updated_at: string;
}

interface SavingsEntryRow {
  id: string;
  workspace_id: string;
  goal_id: string;
  type: "deposit" | "withdraw";
  amount: number;
  note: string;
  source: string;
  created_by: string | null;
  created_at: string;
}

interface WorkspaceContext {
  id: string;
  name: string;
  category: string;
  enabledModules: string[];
  isPersonal: boolean;
  role: string;
  canEdit: boolean;
}

interface FileAttachment {
  id: string;
  filename: string;
  title: string;
  format: FileFormat;
  mime_type: string;
  size_bytes: number;
  row_count: number;
  content: string;
}

interface GeminiPart {
  text?: string;
  thought?: boolean;
  thoughtSignature?: string;
  functionCall?: {
    name: string;
    args?: JsonMap;
  };
  functionResponse?: {
    name: string;
    response: JsonMap;
  };
  [key: string]: unknown;
}

interface GeminiContent {
  role: "user" | "model";
  parts: GeminiPart[];
}

interface PendingActionRow {
  id: string;
  workspace_id: string;
  user_id: string;
  message_id: string | null;
  action_type: string;
  summary: string;
  payload: JsonMap;
  status: string;
  error_message: string | null;
  expires_at: string;
  resolved_at: string | null;
  created_at: string;
}

interface ModelTarget {
  model: string;
  thinkingLevel: string;
}

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// Urutan fallback dari model paling pintar ke paling lega kuotanya.
// Thinking level disetel per model agar hemat token sekaligus minim salah tool-call.
const MODEL_CHAIN: ModelTarget[] = [
  { model: "gemini-4-hydrogen", thinkingLevel: "MEDIUM" },
  { model: "gemini-helium", thinkingLevel: "MEDIUM" },
  { model: "gemini-3.8-flash", thinkingLevel: "MEDIUM" },
  { model: "gemini-3.1-flash-lite", thinkingLevel: "HIGH" },
];

const RETRYABLE_STATUSES = [500, 503, 504];
const MAX_GEMINI_ATTEMPTS = 2;
const COOLDOWN_MS = 5 * 60 * 1000;
const modelCooldownUntil = new Map<string, number>();

const MAX_HISTORY_MESSAGES = 12;
const MAX_TOOL_LOOPS = 5;
const MAX_MESSAGE_LENGTH = 4000;
const MAX_EXPORT_ROWS = 500;
const MAX_FILE_BYTES = 180_000;
const MAX_CUSTOM_CONTENT_CHARS = 40_000;
const PAGE_SIZE = 1000;
const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function jsonResponse(body: JsonMap, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function toInt(value: unknown): number {
  if (typeof value === "number" && Number.isFinite(value)) {
    return Math.trunc(value);
  }
  const parsed = Number.parseInt(String(value ?? ""), 10);
  return Number.isFinite(parsed) ? parsed : 0;
}

function toNullableInt(value: unknown): number | null {
  if (value === null || value === undefined || value === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? Math.trunc(parsed) : null;
}

function clamp(n: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, n));
}

function formatRupiah(amount: number): string {
  const neg = amount < 0;
  const abs = Math.abs(Math.trunc(amount));
  const formatted = abs.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
  return neg ? `-Rp${formatted}` : `Rp${formatted}`;
}

function dateOnlyFromParts(parts: DateParts): string {
  const y = String(parts.year).padStart(4, "0");
  const m = String(parts.month).padStart(2, "0");
  const d = String(parts.day).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function parseDateOnly(raw: unknown): DateParts | null {
  if (typeof raw !== "string") return null;
  const trimmed = raw.trim();
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(trimmed);
  if (!match) return null;
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const test = new Date(Date.UTC(year, month - 1, day));
  if (
    test.getUTCFullYear() !== year ||
    test.getUTCMonth() !== month - 1 ||
    test.getUTCDate() !== day
  ) {
    return null;
  }
  return { year, month, day };
}

function jakartaTodayParts(now = new Date()): DateParts {
  const fmt = new Intl.DateTimeFormat("en-CA", {
    timeZone: "Asia/Jakarta",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  });
  const parts = fmt.formatToParts(now);
  const year = Number(parts.find((p) => p.type === "year")?.value ?? "2026");
  const month = Number(parts.find((p) => p.type === "month")?.value ?? "1");
  const day = Number(parts.find((p) => p.type === "day")?.value ?? "1");
  return { year, month, day };
}

function formatWibDateTime(iso: string): string {
  const dt = new Date(iso);
  if (Number.isNaN(dt.getTime())) return iso;
  const parts = new Intl.DateTimeFormat("en-GB", {
    timeZone: "Asia/Jakarta",
    day: "2-digit",
    month: "2-digit",
    year: "numeric",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  }).formatToParts(dt);
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  const months = [
    "Jan", "Feb", "Mar", "Apr", "Mei", "Jun",
    "Jul", "Agu", "Sep", "Okt", "Nov", "Des",
  ];
  const mIdx = clamp(Number(get("month")) - 1, 0, 11);
  const hh = get("hour") === "24" ? "00" : get("hour");
  return `${get("day")} ${months[mIdx]} ${get("year")}, ${hh}:${get("minute")}`;
}

function addDays(base: DateParts, days: number): DateParts {
  const dt = new Date(Date.UTC(base.year, base.month - 1, base.day + days));
  return {
    year: dt.getUTCFullYear(),
    month: dt.getUTCMonth() + 1,
    day: dt.getUTCDate(),
  };
}

function diffDays(later: DateParts, earlier: DateParts): number {
  const a = Date.UTC(later.year, later.month - 1, later.day);
  const b = Date.UTC(earlier.year, earlier.month - 1, earlier.day);
  return Math.round((a - b) / 86_400_000);
}

function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

function addMonthsSafe(
  base: DateParts,
  months: number,
  desiredDay: number | null,
): DateParts {
  const totalMonths = base.month - 1 + months;
  const year = base.year + Math.floor(totalMonths / 12);
  const month = ((totalMonths % 12) + 12) % 12 + 1;
  const lastDay = daysInMonth(year, month);
  const day = clamp(desiredDay ?? base.day, 1, lastDay);
  return { year, month, day };
}

function isoWeekday(parts: DateParts): number {
  const jsDay = new Date(Date.UTC(parts.year, parts.month - 1, parts.day))
    .getUTCDay();
  return jsDay === 0 ? 7 : jsDay; // 1=Senin .. 7=Minggu
}

function nextWeeklyDate(today: DateParts, anchorWeekday: number): DateParts {
  const target = clamp(anchorWeekday, 1, 7);
  const diff = (target - isoWeekday(today) + 7) % 7;
  return addDays(today, diff);
}

function nextMonthlyDate(today: DateParts, anchorDay: number): DateParts {
  const safeAnchor = clamp(anchorDay, 1, 28);
  const candidate = addMonthsSafe(today, 0, safeAnchor);
  if (diffDays(candidate, today) >= 0) return candidate;
  return addMonthsSafe(today, 1, safeAnchor);
}

function formatShortDate(parts: DateParts): string {
  const months = [
    "Jan", "Feb", "Mar", "Apr", "Mei", "Jun",
    "Jul", "Agu", "Sep", "Okt", "Nov", "Des",
  ];
  return `${parts.day} ${months[parts.month - 1]} ${parts.year}`;
}

function toWibMsRange(
  preset: DateFilterPreset,
  startRaw?: unknown,
  endRaw?: unknown,
): { startMs: number | null; endMs: number | null } {
  const today = jakartaTodayParts();
  const startOf = (p: DateParts) =>
    Date.parse(`${dateOnlyFromParts(p)}T00:00:00+07:00`);
  const endOf = (p: DateParts) =>
    Date.parse(`${dateOnlyFromParts(p)}T23:59:59.999+07:00`);

  switch (preset) {
    case "today":
      return { startMs: startOf(today), endMs: endOf(today) };
    case "last7Days":
      return { startMs: startOf(addDays(today, -6)), endMs: endOf(today) };
    case "thisMonth": {
      const start = { year: today.year, month: today.month, day: 1 };
      const end = {
        year: today.year,
        month: today.month,
        day: daysInMonth(today.year, today.month),
      };
      return { startMs: startOf(start), endMs: endOf(end) };
    }
    case "custom": {
      const s = parseDateOnly(startRaw);
      const e = parseDateOnly(endRaw);
      if (!s || !e) return { startMs: null, endMs: null };
      return { startMs: startOf(s), endMs: endOf(e) };
    }
    case "all":
    default:
      return { startMs: null, endMs: null };
  }
}

function parseCadence(raw: unknown): SavingsCadence {
  if (raw === "daily" || raw === "weekly" || raw === "monthly") return raw;
  return "none";
}

function cadenceLabel(cadence: SavingsCadence): string {
  switch (cadence) {
    case "daily":
      return "Harian";
    case "weekly":
      return "Mingguan";
    case "monthly":
      return "Bulanan";
    default:
      return "Bebas";
  }
}

function normalizeFileFormat(raw: unknown): FileFormat {
  const s = String(raw ?? "csv").trim().toLowerCase();
  if (s === "csv" || s === "excel" || s === "xlsx") return "csv";
  if (s === "md" || s === "markdown") return "md";
  if (s === "json") return "json";
  return "txt";
}

function mimeForFormat(format: FileFormat): string {
  switch (format) {
    case "csv":
      return "text/csv";
    case "md":
      return "text/markdown";
    case "json":
      return "application/json";
    default:
      return "text/plain";
  }
}

function sanitizeFilename(
  raw: unknown,
  fallbackStem: string,
  format: FileFormat,
): string {
  const base = typeof raw === "string" && raw.trim() ? raw.trim() : fallbackStem;
  const withoutExt = base.replace(/\.(csv|md|markdown|txt|json|xlsx|xls)$/i, "");
  const slug = withoutExt
    .toLowerCase()
    .replace(/[^a-z0-9_-]+/g, "-")
    .replace(/-+/g, "-")
    .replace(/^-|-$/g, "")
    .slice(0, 60);
  const safeStem = slug || fallbackStem;
  return `${safeStem}.${format}`;
}

function csvCell(value: unknown): string {
  const raw = value === null || value === undefined ? "" : String(value);
  // Hindari formula injection Excel untuk teks non-angka negatif
  const neutralized = /^[=+@\t\r]/.test(raw) ? `'${raw}` : raw;
  if (/[",\n\r]/.test(neutralized)) {
    return `"${neutralized.replace(/"/g, '""')}"`;
  }
  return neutralized;
}

function csvRow(cells: unknown[]): string {
  return cells.map(csvCell).join(",");
}

function mdCell(value: unknown): string {
  return String(value ?? "")
    .replace(/\r?\n/g, " ")
    .replace(/\|/g, "\\|")
    .trim();
}

function txTypeLabel(type: TransactionType): string {
  if (type === "income") return "Pemasukan";
  if (type === "transfer") return "Transfer";
  return "Pengeluaran";
}

function datePresetLabel(
  preset: DateFilterPreset,
  startRaw?: unknown,
  endRaw?: unknown,
): string {
  switch (preset) {
    case "today":
      return "Hari Ini";
    case "last7Days":
      return "7 Hari Terakhir";
    case "thisMonth":
      return "Bulan Ini";
    case "custom":
      return `${String(startRaw ?? "-")} s.d. ${String(endRaw ?? "-")}`;
    default:
      return "Semua Periode";
  }
}

async function fetchAllWallets(
  client: SupabaseClient,
  workspaceId: string,
): Promise<WalletRow[]> {
  const out: WalletRow[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await client
      .from("wallets")
      .select(
        "id, name, initial_balance, target_amount, target_date, " +
        "savings_cadence, planned_amount, anchor_day, is_active, " +
        "inactive_reason, completed_at, deactivated_at",
      )
      .eq("workspace_id", workspaceId)
      .order("created_at", { ascending: true })
      .range(from, from + PAGE_SIZE - 1);
    if (error) throw new Error(error.message);
    const rows = (data ?? []) as Array<Record<string, unknown>>;
    for (const r of rows) {
      out.push({
        id: String(r.id),
        name: String(r.name),
        initial_balance: toInt(r.initial_balance),
        target_amount: r.target_amount == null ? null : toInt(r.target_amount),
        target_date: r.target_date ? String(r.target_date) : null,
        savings_cadence: parseCadence(r.savings_cadence),
        planned_amount:
          r.planned_amount == null ? null : toInt(r.planned_amount),
        anchor_day: r.anchor_day == null ? null : toInt(r.anchor_day),
        is_active: r.is_active !== false,
        inactive_reason: r.inactive_reason ? String(r.inactive_reason) : null,
        completed_at: r.completed_at ? String(r.completed_at) : null,
        deactivated_at: r.deactivated_at ? String(r.deactivated_at) : null,
      });
    }
    if (rows.length < PAGE_SIZE) break;
  }
  return out;
}

async function fetchAllTransactions(
  client: SupabaseClient,
  workspaceId: string,
): Promise<TransactionRow[]> {
  const out: TransactionRow[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await client
      .from("transactions")
      .select(
        "id, type, target_wallet_id, category, note, source, raw_text, created_at, " +
        "transaction_splits(wallet_id, amount)",
      )
      .eq("workspace_id", workspaceId)
      .order("created_at", { ascending: false })
      .range(from, from + PAGE_SIZE - 1);
    if (error) throw new Error(error.message);
    const rows = (data ?? []) as Array<Record<string, unknown>>;
    for (const r of rows) {
      const rawSplits = Array.isArray(r.transaction_splits)
        ? (r.transaction_splits as Array<Record<string, unknown>>)
        : [];
      const rawType = String(r.type ?? "expense");
      const type: TransactionType =
        rawType === "income" || rawType === "transfer" ? rawType : "expense";
      out.push({
        id: String(r.id),
        type,
        target_wallet_id: r.target_wallet_id
          ? String(r.target_wallet_id)
          : null,
        category: String(r.category ?? "Lainnya"),
        note: String(r.note ?? ""),
        source: String(r.source ?? "manual"),
        raw_text: r.raw_text ? String(r.raw_text) : null,
        created_at: String(r.created_at),
        splits: rawSplits.map((s) => ({
          wallet_id: String(s.wallet_id),
          amount: toInt(s.amount),
        })),
      });
    }
    if (rows.length < PAGE_SIZE) break;
  }
  return out;
}

async function fetchAllSavingsGoals(
  client: SupabaseClient,
  workspaceId: string,
): Promise<SavingsGoalRow[]> {
  const out: SavingsGoalRow[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await client
      .from("savings_goals")
      .select(
        "id, workspace_id, name, target_amount, initial_amount, target_date, " +
        "cadence, planned_amount, anchor_day, note, is_active, " +
        "inactive_reason, completed_at, deactivated_at, created_by, " +
        "created_at, updated_at",
      )
      .eq("workspace_id", workspaceId)
      .order("created_at", { ascending: true })
      .range(from, from + PAGE_SIZE - 1);
    if (error) throw new Error(error.message);
    const rows = (data ?? []) as Array<Record<string, unknown>>;
    for (const r of rows) {
      out.push({
        id: String(r.id),
        workspace_id: String(r.workspace_id),
        name: String(r.name),
        target_amount: toInt(r.target_amount),
        initial_amount: toInt(r.initial_amount),
        target_date: r.target_date ? String(r.target_date) : null,
        cadence: parseCadence(r.cadence),
        planned_amount:
          r.planned_amount == null ? null : toInt(r.planned_amount),
        anchor_day: r.anchor_day == null ? null : toInt(r.anchor_day),
        note: String(r.note ?? ""),
        is_active: r.is_active !== false,
        inactive_reason: r.inactive_reason ? String(r.inactive_reason) : null,
        completed_at: r.completed_at ? String(r.completed_at) : null,
        deactivated_at: r.deactivated_at ? String(r.deactivated_at) : null,
        created_by: r.created_by ? String(r.created_by) : null,
        created_at: String(r.created_at),
        updated_at: String(r.updated_at),
      });
    }
    if (rows.length < PAGE_SIZE) break;
  }
  return out;
}

async function fetchAllSavingsEntries(
  client: SupabaseClient,
  workspaceId: string,
): Promise<SavingsEntryRow[]> {
  const out: SavingsEntryRow[] = [];
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await client
      .from("savings_entries")
      .select(
        "id, workspace_id, goal_id, type, amount, note, source, created_by, created_at",
      )
      .eq("workspace_id", workspaceId)
      .order("created_at", { ascending: false })
      .range(from, from + PAGE_SIZE - 1);
    if (error) throw new Error(error.message);
    const rows = (data ?? []) as Array<Record<string, unknown>>;
    for (const r of rows) {
      out.push({
        id: String(r.id),
        workspace_id: String(r.workspace_id),
        goal_id: String(r.goal_id),
        type: r.type === "withdraw" ? "withdraw" : "deposit",
        amount: toInt(r.amount),
        note: String(r.note ?? ""),
        source: String(r.source ?? "manual"),
        created_by: r.created_by ? String(r.created_by) : null,
        created_at: String(r.created_at),
      });
    }
    if (rows.length < PAGE_SIZE) break;
  }
  return out;
}

async function fetchProfileNames(
  client: SupabaseClient,
  userIds: string[],
): Promise<ProfileNameMap> {
  const map: ProfileNameMap = new Map();
  const unique = [...new Set(userIds.filter((id) => id.length > 0))];
  if (unique.length === 0) return map;
  const { data } = await client
    .from("profiles")
    .select("id, display_name")
    .in("id", unique);
  for (const row of (data ?? []) as Array<Record<string, unknown>>) {
    map.set(String(row.id), String(row.display_name));
  }
  return map;
}

function txTotalAmount(tx: TransactionRow): number {
  return tx.splits.reduce((acc, s) => acc + s.amount, 0);
}

function txAmountForWallet(tx: TransactionRow, walletId: string): number {
  return tx.splits
    .filter((s) => s.wallet_id === walletId)
    .reduce((acc, s) => acc + s.amount, 0);
}

function txAmountForWallets(
  tx: TransactionRow,
  walletIds: Set<string>,
): number {
  return tx.splits
    .filter((s) => walletIds.has(s.wallet_id))
    .reduce((acc, s) => acc + s.amount, 0);
}

function computeWalletBalance(
  wallet: WalletRow,
  allTxs: TransactionRow[],
): number {
  let balance = wallet.initial_balance;
  for (const tx of allTxs) {
    const part = txAmountForWallet(tx, wallet.id);
    if (tx.type === "income") {
      balance += part;
    } else if (tx.type === "expense") {
      balance -= part;
    } else {
      balance -= part;
      if (tx.target_wallet_id === wallet.id) {
        balance += txTotalAmount(tx);
      }
    }
  }
  return balance;
}

function evaluateWalletGoal(
  wallet: WalletRow,
  currentBalance: number,
): JsonMap | null {
  const target = wallet.target_amount;
  if (target === null || target <= 0) return null;
  const today = jakartaTodayParts();
  const remaining = Math.max(0, target - currentBalance);
  const progress = clamp(currentBalance / target, 0, 1);
  const isCompleted = currentBalance >= target;

  if (isCompleted) {
    return {
      target_amount: target,
      current_balance: currentBalance,
      remaining: 0,
      progress_percent: 100,
      cadence: wallet.savings_cadence,
      planned_amount: wallet.planned_amount,
      is_completed: true,
    };
  }

  const cadence = wallet.savings_cadence;
  const planned = wallet.planned_amount;

  if (cadence !== "none" && planned !== null && planned > 0) {
    const periods = Math.ceil(remaining / planned);
    let estDate = today;
    if (cadence === "daily") estDate = addDays(today, periods);
    else if (cadence === "weekly") estDate = addDays(today, periods * 7);
    else if (cadence === "monthly") estDate = addMonthsSafe(today, periods, today.day);
    return {
      target_amount: target,
      current_balance: currentBalance,
      remaining,
      progress_percent: Math.round(progress * 1000) / 10,
      cadence,
      planned_amount: planned,
      periods_remaining: periods,
      estimated_completion_date: dateOnlyFromParts(estDate),
      is_completed: false,
    };
  }

  const targetParts = parseDateOnly(wallet.target_date);
  if (targetParts) {
    const daysLeft = diffDays(targetParts, today);
    const effective = cadence === "none" ? "monthly" : cadence;
    let periods = 1;
    if (effective === "daily") periods = daysLeft <= 0 ? 1 : daysLeft;
    else if (effective === "weekly") {
      periods = daysLeft <= 0 ? 1 : Math.ceil(daysLeft / 7);
    } else if (effective === "monthly") {
      const months =
        (targetParts.year - today.year) * 12 +
        (targetParts.month - today.month) +
        (targetParts.day > today.day ? 1 : 0);
      periods = months <= 0 ? 1 : months;
    }
    return {
      target_amount: target,
      current_balance: currentBalance,
      remaining,
      progress_percent: Math.round(progress * 1000) / 10,
      cadence: effective,
      suggested_per_period: Math.ceil(remaining / periods),
      periods_remaining: periods,
      estimated_completion_date: dateOnlyFromParts(targetParts),
      is_completed: false,
    };
  }

  return {
    target_amount: target,
    current_balance: currentBalance,
    remaining,
    progress_percent: Math.round(progress * 1000) / 10,
    cadence,
    planned_amount: planned,
    is_completed: false,
  };
}

function evaluateSavingsGoal(
  goal: SavingsGoalRow,
  currentAmount: number,
): JsonMap {
  const today = jakartaTodayParts();
  const isCompleted = goal.target_amount > 0 && currentAmount >= goal.target_amount;
  const remaining = isCompleted ? 0 : Math.max(0, goal.target_amount - currentAmount);
  const progress =
    goal.target_amount <= 0 ? 0 : clamp(currentAmount / goal.target_amount, 0, 1);

  let nextDueDate: DateParts | null = null;
  if (!isCompleted) {
    if (goal.cadence === "daily") nextDueDate = today;
    else if (goal.cadence === "weekly" && goal.anchor_day !== null) {
      nextDueDate = nextWeeklyDate(today, goal.anchor_day);
    } else if (goal.cadence === "monthly" && goal.anchor_day !== null) {
      nextDueDate = nextMonthlyDate(today, clamp(goal.anchor_day, 1, 28));
    }
  }

  let suggestedPerPeriod: number | null = null;
  let remainingPeriods: number | null = null;
  let estimatedCompletionDate: DateParts | null = null;

  if (!isCompleted) {
    const hasPlan =
      goal.cadence !== "none" &&
      goal.planned_amount !== null &&
      goal.planned_amount > 0;
    if (hasPlan) {
      const periods = Math.ceil(remaining / (goal.planned_amount as number));
      remainingPeriods = periods;
      if (goal.cadence === "daily") {
        estimatedCompletionDate = addDays(today, periods);
      } else if (goal.cadence === "weekly") {
        const first = nextDueDate ?? today;
        estimatedCompletionDate = addDays(first, (periods - 1) * 7);
      } else if (goal.cadence === "monthly") {
        const first = nextDueDate ?? today;
        estimatedCompletionDate = addMonthsSafe(
          first,
          periods - 1,
          clamp(goal.anchor_day ?? first.day, 1, 28),
        );
      }
    } else {
      const targetParts = parseDateOnly(goal.target_date);
      if (targetParts) {
        estimatedCompletionDate = targetParts;
        if (goal.cadence !== "none") {
          const daysLeft = diffDays(targetParts, today);
          if (daysLeft <= 0) {
            remainingPeriods = 1;
            suggestedPerPeriod = remaining;
          } else {
            let periods = 1;
            if (goal.cadence === "daily") periods = daysLeft;
            else if (goal.cadence === "weekly") periods = Math.ceil(daysLeft / 7);
            else if (goal.cadence === "monthly") {
              periods = Math.ceil(daysLeft / 30);
            }
            remainingPeriods = Math.max(1, periods);
            suggestedPerPeriod = Math.ceil(remaining / remainingPeriods);
          }
        }
      }
    }
  }

  return {
    target_amount: goal.target_amount,
    current_amount: currentAmount,
    remaining,
    progress_percent: Math.round(progress * 1000) / 10,
    is_completed: isCompleted,
    cadence: goal.cadence,
    planned_amount: goal.planned_amount,
    anchor_day: goal.anchor_day,
    suggested_per_period: suggestedPerPeriod,
    remaining_periods: remainingPeriods,
    next_due_date: nextDueDate ? dateOnlyFromParts(nextDueDate) : null,
    estimated_completion_date: estimatedCompletionDate
      ? dateOnlyFromParts(estimatedCompletionDate)
      : null,
  };
}

function buildToolDeclarations(
  enabledModules: string[],
  canEdit: boolean,
): JsonMap[] {
  const hasCash = enabledModules.includes("cash_tracker");
  const hasSavings = enabledModules.includes("savings");

  const decls: JsonMap[] = [
    {
      name: "get_workspace_overview",
      description:
        "Membaca ringkasan ruang aktif, modul yang aktif, peran user, tanggal WIB hari ini, dan total saldo kas/tabungan.",
      parameters: { type: "OBJECT", properties: {} },
    },
    {
      name: "generate_data_file",
      description:
        "Membuat file lampiran (csv/md/txt/json) untuk dikirim ke user. " +
        "HANYA panggil tool ini jika user secara eksplisit meminta data/teks dijadikan file atau diekspor. " +
        "Untuk data database (transactions, cash_summary, savings_goals, savings_entries, full_report), " +
        "server langsung menyusun isi file dari database sehingga sangat hemat token. " +
        "Gunakan custom_text hanya jika user minta catatan/template/kode di luar database dijadikan file.",
      parameters: {
        type: "OBJECT",
        properties: {
          dataset: {
            type: "STRING",
            description:
              "Pilih salah satu: transactions, cash_summary, savings_goals, savings_entries, full_report, custom_text",
          },
          format: {
            type: "STRING",
            description: "Format file: csv (siap buka di Excel), md, txt, atau json",
          },
          filename: {
            type: "STRING",
            description: "Nama file singkat tanpa ekstensi (contoh: transaksi-desember-2026)",
          },
          title: {
            type: "STRING",
            description: "Judul file yang tampil di kartu lampiran",
          },
          date_preset: {
            type: "STRING",
            description: "all, today, last7Days, thisMonth, atau custom",
          },
          start_date: {
            type: "STRING",
            description: "YYYY-MM-DD (jika date_preset=custom)",
          },
          end_date: {
            type: "STRING",
            description: "YYYY-MM-DD (jika date_preset=custom)",
          },
          tx_type: {
            type: "STRING",
            description: "Untuk dataset=transactions: all, income, expense, atau transfer",
          },
          category: { type: "STRING" },
          wallet_id: { type: "STRING" },
          goal_id: { type: "STRING" },
          entry_type: {
            type: "STRING",
            description: "Untuk dataset=savings_entries: all, deposit, atau withdraw",
          },
          search: { type: "STRING" },
          include_inactive: { type: "BOOLEAN" },
          custom_content: {
            type: "STRING",
            description:
              "HANYA diisi jika dataset=custom_text. Jangan isi untuk data keuangan database.",
          },
        },
        required: ["dataset", "format"],
      },
    },
  ];

  if (hasCash) {
    decls.push(
      {
        name: "get_cash_summary",
        description:
          "Membaca saldo setiap dompet, evaluasi target dompet, total pemasukan/pengeluaran/transfer, dan rincian pengeluaran per kategori.",
        parameters: {
          type: "OBJECT",
          properties: {
            date_preset: {
              type: "STRING",
              description: "Salah satu: all, today, last7Days, thisMonth, custom",
            },
            start_date: {
              type: "STRING",
              description: "Format YYYY-MM-DD (wajib jika date_preset=custom)",
            },
            end_date: {
              type: "STRING",
              description: "Format YYYY-MM-DD (wajib jika date_preset=custom)",
            },
            wallet_id: { type: "STRING" },
            include_inactive: { type: "BOOLEAN" },
          },
        },
      },
      {
        name: "get_transactions",
        description: "Membaca daftar transaksi Cash Tracker di ruang aktif.",
        parameters: {
          type: "OBJECT",
          properties: {
            limit: { type: "INTEGER" },
            type: { type: "STRING", description: "all, income, expense, atau transfer" },
            category: { type: "STRING" },
            wallet_id: { type: "STRING" },
            start_date: { type: "STRING", description: "YYYY-MM-DD" },
            end_date: { type: "STRING", description: "YYYY-MM-DD" },
            search: { type: "STRING" },
          },
        },
      },
    );

    if (canEdit) {
      decls.push(
        {
          name: "propose_add_transaction",
          description:
            "Membuat usulan tambah transaksi (pemasukan/pengeluaran/transfer) yang menunggu konfirmasi user. Tidak langsung menulis ke database.",
          parameters: {
            type: "OBJECT",
            properties: {
              type: { type: "STRING", description: "income, expense, atau transfer" },
              splits: {
                type: "ARRAY",
                description: "Daftar dompet sumber dan nominal.",
                items: {
                  type: "OBJECT",
                  properties: {
                    wallet_id: { type: "STRING" },
                    amount: { type: "INTEGER" },
                  },
                  required: ["wallet_id", "amount"],
                },
              },
              target_wallet_id: {
                type: "STRING",
                description: "Wajib jika type=transfer",
              },
              category: { type: "STRING" },
              note: { type: "STRING" },
            },
            required: ["type", "splits", "category"],
          },
        },
        {
          name: "propose_delete_transaction",
          description: "Membuat usulan hapus transaksi yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              transaction_id: { type: "STRING" },
            },
            required: ["transaction_id"],
          },
        },
        {
          name: "propose_add_wallet",
          description: "Membuat usulan tambah dompet baru yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              name: { type: "STRING" },
              initial_balance: { type: "INTEGER" },
              target_amount: { type: "INTEGER" },
              target_date: { type: "STRING", description: "YYYY-MM-DD" },
              savings_cadence: {
                type: "STRING",
                description: "none, daily, weekly, atau monthly",
              },
              planned_amount: { type: "INTEGER" },
              anchor_day: {
                type: "INTEGER",
                description: "1-7 untuk mingguan, 1-28 untuk bulanan",
              },
            },
            required: ["name", "initial_balance"],
          },
        },
        {
          name: "propose_update_wallet",
          description: "Membuat usulan ubah dompet yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              wallet_id: { type: "STRING" },
              name: { type: "STRING" },
              initial_balance: { type: "INTEGER" },
              target_amount: { type: "INTEGER" },
              clear_target_amount: { type: "BOOLEAN" },
              target_date: { type: "STRING", description: "YYYY-MM-DD" },
              clear_target_date: { type: "BOOLEAN" },
              savings_cadence: {
                type: "STRING",
                description: "none, daily, weekly, atau monthly",
              },
              planned_amount: { type: "INTEGER" },
              clear_planned_amount: { type: "BOOLEAN" },
              anchor_day: { type: "INTEGER" },
              clear_anchor_day: { type: "BOOLEAN" },
            },
            required: ["wallet_id"],
          },
        },
        {
          name: "propose_set_wallet_active",
          description: "Membuat usulan aktifkan atau nonaktifkan dompet.",
          parameters: {
            type: "OBJECT",
            properties: {
              wallet_id: { type: "STRING" },
              is_active: { type: "BOOLEAN" },
            },
            required: ["wallet_id", "is_active"],
          },
        },
        {
          name: "propose_delete_wallet",
          description:
            "Membuat usulan hapus dompet (hanya bisa jika dompet belum punya riwayat transaksi).",
          parameters: {
            type: "OBJECT",
            properties: {
              wallet_id: { type: "STRING" },
            },
            required: ["wallet_id"],
          },
        },
      );
    }
  }

  if (hasSavings) {
    decls.push(
      {
        name: "get_savings_summary",
        description:
          "Membaca semua target tabungan, saldo saat ini, evaluasi jadwal/estimasi lunas sesuai kalender asli, dan kontribusi anggota.",
        parameters: {
          type: "OBJECT",
          properties: {
            include_inactive: { type: "BOOLEAN" },
          },
        },
      },
      {
        name: "get_savings_entries",
        description: "Membaca riwayat setor/tarik tabungan di ruang aktif.",
        parameters: {
          type: "OBJECT",
          properties: {
            goal_id: { type: "STRING" },
            type: { type: "STRING", description: "all, deposit, atau withdraw" },
            limit: { type: "INTEGER" },
          },
        },
      },
    );

    if (canEdit) {
      decls.push(
        {
          name: "propose_add_savings_goal",
          description:
            "Membuat usulan tambah target tabungan baru yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              name: { type: "STRING" },
              target_amount: { type: "INTEGER" },
              initial_amount: { type: "INTEGER" },
              target_date: { type: "STRING", description: "YYYY-MM-DD" },
              cadence: {
                type: "STRING",
                description: "none, daily, weekly, atau monthly",
              },
              planned_amount: { type: "INTEGER" },
              anchor_day: {
                type: "INTEGER",
                description: "1-7 untuk mingguan (1=Senin..7=Minggu), 1-28 untuk bulanan",
              },
              note: { type: "STRING" },
            },
            required: ["name", "target_amount"],
          },
        },
        {
          name: "propose_update_savings_goal",
          description:
            "Membuat usulan ubah target tabungan yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              goal_id: { type: "STRING" },
              name: { type: "STRING" },
              target_amount: { type: "INTEGER" },
              initial_amount: { type: "INTEGER" },
              target_date: { type: "STRING", description: "YYYY-MM-DD" },
              clear_target_date: { type: "BOOLEAN" },
              cadence: {
                type: "STRING",
                description: "none, daily, weekly, atau monthly",
              },
              planned_amount: { type: "INTEGER" },
              clear_planned_amount: { type: "BOOLEAN" },
              anchor_day: { type: "INTEGER" },
              clear_anchor_day: { type: "BOOLEAN" },
              note: { type: "STRING" },
            },
            required: ["goal_id"],
          },
        },
        {
          name: "propose_set_savings_goal_active",
          description: "Membuat usulan aktifkan atau nonaktifkan target tabungan.",
          parameters: {
            type: "OBJECT",
            properties: {
              goal_id: { type: "STRING" },
              is_active: { type: "BOOLEAN" },
            },
            required: ["goal_id", "is_active"],
          },
        },
        {
          name: "propose_delete_savings_goal",
          description:
            "Membuat usulan hapus target tabungan (hanya jika belum ada riwayat setor/tarik).",
          parameters: {
            type: "OBJECT",
            properties: {
              goal_id: { type: "STRING" },
            },
            required: ["goal_id"],
          },
        },
        {
          name: "propose_add_savings_entry",
          description:
            "Membuat usulan setor atau tarik tabungan yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              goal_id: { type: "STRING" },
              type: { type: "STRING", description: "deposit atau withdraw" },
              amount: { type: "INTEGER" },
              note: { type: "STRING" },
            },
            required: ["goal_id", "type", "amount"],
          },
        },
        {
          name: "propose_delete_savings_entry",
          description:
            "Membuat usulan hapus riwayat setor/tarik tabungan yang menunggu konfirmasi user.",
          parameters: {
            type: "OBJECT",
            properties: {
              entry_id: { type: "STRING" },
            },
            required: ["entry_id"],
          },
        },
      );
    }
  }

  return decls;
}

async function executeReadTool(
  name: string,
  args: JsonMap,
  userClient: SupabaseClient,
  ws: WorkspaceContext,
): Promise<JsonMap> {
  const hasCash = ws.enabledModules.includes("cash_tracker");
  const hasSavings = ws.enabledModules.includes("savings");

  if (name === "get_workspace_overview") {
    const today = jakartaTodayParts();
    const overview: JsonMap = {
      workspace_id: ws.id,
      workspace_name: ws.name,
      category: ws.category,
      is_personal: ws.isPersonal,
      enabled_modules: ws.enabledModules,
      user_role: ws.role,
      can_edit: ws.canEdit,
      today_wib: dateOnlyFromParts(today),
    };

    if (hasCash) {
      const [wallets, txs] = await Promise.all([
        fetchAllWallets(userClient, ws.id),
        fetchAllTransactions(userClient, ws.id),
      ]);
      const activeWallets = wallets.filter((w) => w.is_active);
      const totalActiveBalance = activeWallets.reduce(
        (sum, w) => sum + computeWalletBalance(w, txs),
        0,
      );
      overview.cash_tracker = {
        active_wallet_count: activeWallets.length,
        inactive_wallet_count: wallets.length - activeWallets.length,
        transaction_count: txs.length,
        total_active_balance: totalActiveBalance,
      };
    }

    if (hasSavings) {
      const [goals, entries] = await Promise.all([
        fetchAllSavingsGoals(userClient, ws.id),
        fetchAllSavingsEntries(userClient, ws.id),
      ]);
      const activeGoals = goals.filter((g) => g.is_active);
      let collectedActive = 0;
      let targetActive = 0;
      for (const g of activeGoals) {
        const bal = entries
          .filter((e) => e.goal_id === g.id)
          .reduce(
            (sum, e) => sum + (e.type === "deposit" ? e.amount : -e.amount),
            g.initial_amount,
          );
        collectedActive += bal;
        targetActive += g.target_amount;
      }
      overview.savings = {
        active_goal_count: activeGoals.length,
        inactive_goal_count: goals.length - activeGoals.length,
        entry_count: entries.length,
        total_collected_active: collectedActive,
        total_target_active: targetActive,
      };
    }

    return overview;
  }

  if (name === "get_cash_summary") {
    if (!hasCash) return { error: "Modul cash_tracker tidak aktif di ruang ini." };
    const [wallets, txs] = await Promise.all([
      fetchAllWallets(userClient, ws.id),
      fetchAllTransactions(userClient, ws.id),
    ]);
    const includeInactive = args.include_inactive === true;
    const rawPreset = String(args.date_preset ?? "all");
    const preset: DateFilterPreset =
      rawPreset === "today" ||
        rawPreset === "last7Days" ||
        rawPreset === "thisMonth" ||
        rawPreset === "custom"
        ? rawPreset
        : "all";
    const walletFilter =
      typeof args.wallet_id === "string" && args.wallet_id.trim().length > 0
        ? args.wallet_id.trim()
        : null;

    const { startMs, endMs } = toWibMsRange(
      preset,
      args.start_date,
      args.end_date,
    );
    const activeIds = new Set(
      wallets.filter((w) => w.is_active).map((w) => w.id),
    );
    const visibleWallets = includeInactive
      ? wallets
      : wallets.filter((w) => w.is_active);

    const walletSummaries = visibleWallets.map((w) => {
      const balance = computeWalletBalance(w, txs);
      return {
        id: w.id,
        name: w.name,
        is_active: w.is_active,
        initial_balance: w.initial_balance,
        current_balance: balance,
        goal: evaluateWalletGoal(w, balance),
      };
    });

    const filteredTxs = txs.filter((tx) => {
      const ms = Date.parse(tx.created_at);
      if (startMs !== null && ms < startMs) return false;
      if (endMs !== null && ms > endMs) return false;
      if (walletFilter) {
        return (
          tx.splits.some((s) => s.wallet_id === walletFilter) ||
          tx.target_wallet_id === walletFilter
        );
      }
      if (!includeInactive) {
        return (
          tx.splits.some((s) => activeIds.has(s.wallet_id)) ||
          (tx.target_wallet_id !== null && activeIds.has(tx.target_wallet_id))
        );
      }
      return true;
    });

    let income = 0;
    let expense = 0;
    let transfer = 0;
    const catBuckets = new Map<
      string,
      { label: string; total: number; count: number }
    >();

    for (const tx of filteredTxs) {
      const amount = walletFilter
        ? txAmountForWallet(tx, walletFilter)
        : includeInactive
          ? txTotalAmount(tx)
          : txAmountForWallets(tx, activeIds);
      if (tx.type === "income") income += amount;
      else if (tx.type === "transfer") transfer += amount;
      else {
        expense += amount;
        if (amount > 0) {
          const label = tx.category.trim() || "Lainnya";
          const key = label.toLowerCase();
          const b = catBuckets.get(key) ?? { label, total: 0, count: 0 };
          b.total += amount;
          b.count += 1;
          catBuckets.set(key, b);
        }
      }
    }

    const categories = [...catBuckets.values()]
      .sort((a, b) => b.total - a.total)
      .map((c) => ({
        category: c.label,
        total: c.total,
        count: c.count,
        percentage: expense > 0 ? Math.round((c.total / expense) * 1000) / 10 : 0,
      }));

    return {
      date_preset: preset,
      total_balance: walletSummaries
        .filter((w) => w.is_active)
        .reduce((s, w) => s + w.current_balance, 0),
      period_income: income,
      period_expense: expense,
      period_transfer: transfer,
      period_net: income - expense,
      transaction_count: filteredTxs.length,
      wallets: walletSummaries,
      expense_by_category: categories,
    };
  }

  if (name === "get_transactions") {
    if (!hasCash) return { error: "Modul cash_tracker tidak aktif di ruang ini." };
    const [wallets, txs] = await Promise.all([
      fetchAllWallets(userClient, ws.id),
      fetchAllTransactions(userClient, ws.id),
    ]);
    const walletNameById = new Map(wallets.map((w) => [w.id, w.name]));
    const limit = clamp(toInt(args.limit ?? 20), 1, 50);
    const typeFilter = String(args.type ?? "all");
    const catFilter =
      typeof args.category === "string"
        ? args.category.trim().toLowerCase()
        : "";
    const walletFilter =
      typeof args.wallet_id === "string" ? args.wallet_id.trim() : "";
    const search =
      typeof args.search === "string" ? args.search.trim().toLowerCase() : "";
    const { startMs, endMs } = toWibMsRange(
      args.start_date && args.end_date ? "custom" : "all",
      args.start_date,
      args.end_date,
    );

    const matched = txs.filter((tx) => {
      if (typeFilter !== "all" && tx.type !== typeFilter) return false;
      if (catFilter && tx.category.toLowerCase() !== catFilter) return false;
      if (walletFilter) {
        const hit =
          tx.splits.some((s) => s.wallet_id === walletFilter) ||
          tx.target_wallet_id === walletFilter;
        if (!hit) return false;
      }
      const ms = Date.parse(tx.created_at);
      if (startMs !== null && ms < startMs) return false;
      if (endMs !== null && ms > endMs) return false;
      if (search) {
        const hay = `${tx.category} ${tx.note}`.toLowerCase();
        if (!hay.includes(search)) return false;
      }
      return true;
    });

    return {
      total_matched: matched.length,
      returned: Math.min(limit, matched.length),
      transactions: matched.slice(0, limit).map((tx) => ({
        id: tx.id,
        type: tx.type,
        total_amount: txTotalAmount(tx),
        category: tx.category,
        note: tx.note,
        created_at: tx.created_at,
        target_wallet_id: tx.target_wallet_id,
        target_wallet_name: tx.target_wallet_id
          ? (walletNameById.get(tx.target_wallet_id) ?? "Dompet terhapus")
          : null,
        splits: tx.splits.map((s) => ({
          wallet_id: s.wallet_id,
          wallet_name: walletNameById.get(s.wallet_id) ?? "Dompet terhapus",
          amount: s.amount,
        })),
      })),
    };
  }

  if (name === "get_savings_summary") {
    if (!hasSavings) return { error: "Modul savings tidak aktif di ruang ini." };
    const [goals, entries] = await Promise.all([
      fetchAllSavingsGoals(userClient, ws.id),
      fetchAllSavingsEntries(userClient, ws.id),
    ]);
    const names = await fetchProfileNames(
      userClient,
      entries.map((e) => e.created_by ?? "").filter(Boolean),
    );
    const includeInactive = args.include_inactive !== false;

    const goalItems = goals
      .filter((g) => includeInactive || g.is_active)
      .map((g) => {
        const related = entries.filter((e) => e.goal_id === g.id);
        const bal = related.reduce(
          (sum, e) => sum + (e.type === "deposit" ? e.amount : -e.amount),
          g.initial_amount,
        );
        return {
          id: g.id,
          name: g.name,
          is_active: g.is_active,
          inactive_reason: g.inactive_reason,
          initial_amount: g.initial_amount,
          entry_count: related.length,
          note: g.note,
          evaluation: evaluateSavingsGoal(g, bal),
        };
      });

    const memberMap = new Map<
      string,
      {
        user_id: string;
        display_name: string;
        total_deposit: number;
        total_withdraw: number;
        entry_count: number;
      }
    >();
    for (const e of entries) {
      const key = e.created_by ?? "system";
      const bucket = memberMap.get(key) ?? {
        user_id: key,
        display_name: e.created_by ? (names.get(e.created_by) ?? "Pengguna") : "Sistem",
        total_deposit: 0,
        total_withdraw: 0,
        entry_count: 0,
      };
      if (e.type === "deposit") bucket.total_deposit += e.amount;
      else bucket.total_withdraw += e.amount;
      bucket.entry_count += 1;
      memberMap.set(key, bucket);
    }

    const memberContributions = [...memberMap.values()]
      .map((m) => ({ ...m, net_amount: m.total_deposit - m.total_withdraw }))
      .sort((a, b) => b.net_amount - a.net_amount);

    const activeItems = goalItems.filter((g) => g.is_active);
    const totalCollectedActive = activeItems.reduce(
      (s, g) => s + toInt((g.evaluation as JsonMap).current_amount),
      0,
    );
    const totalTargetActive = activeItems.reduce(
      (s, g) => s + toInt((g.evaluation as JsonMap).target_amount),
      0,
    );

    return {
      today_wib: dateOnlyFromParts(jakartaTodayParts()),
      total_collected_active: totalCollectedActive,
      total_target_active: totalTargetActive,
      goals: goalItems,
      member_contributions: memberContributions,
    };
  }

  if (name === "get_savings_entries") {
    if (!hasSavings) return { error: "Modul savings tidak aktif di ruang ini." };
    const [goals, entries] = await Promise.all([
      fetchAllSavingsGoals(userClient, ws.id),
      fetchAllSavingsEntries(userClient, ws.id),
    ]);
    const names = await fetchProfileNames(
      userClient,
      entries.map((e) => e.created_by ?? "").filter(Boolean),
    );
    const goalNameById = new Map(goals.map((g) => [g.id, g.name]));
    const goalFilter = typeof args.goal_id === "string" ? args.goal_id.trim() : "";
    const typeFilter = String(args.type ?? "all");
    const limit = clamp(toInt(args.limit ?? 20), 1, 50);

    const matched = entries.filter((e) => {
      if (goalFilter && e.goal_id !== goalFilter) return false;
      if (typeFilter !== "all" && e.type !== typeFilter) return false;
      return true;
    });

    return {
      total_matched: matched.length,
      returned: Math.min(limit, matched.length),
      entries: matched.slice(0, limit).map((e) => ({
        id: e.id,
        goal_id: e.goal_id,
        goal_name: goalNameById.get(e.goal_id) ?? "Target terhapus",
        type: e.type,
        amount: e.amount,
        note: e.note,
        created_by_name: e.created_by ? (names.get(e.created_by) ?? "Pengguna") : "Sistem",
        created_at: e.created_at,
      })),
    };
  }

  return { error: `Tool baca '${name}' tidak dikenali.` };
}

async function executeFileTool(
  args: JsonMap,
  userClient: SupabaseClient,
  ws: WorkspaceContext,
): Promise<{ toolResponse: JsonMap; attachment?: FileAttachment }> {
  const dataset = String(args.dataset ?? "").trim() as ExportDataset;
  const format = normalizeFileFormat(args.format);
  const todayStr = dateOnlyFromParts(jakartaTodayParts());
  const rawPreset = String(args.date_preset ?? "all");
  const preset: DateFilterPreset =
    rawPreset === "today" ||
      rawPreset === "last7Days" ||
      rawPreset === "thisMonth" ||
      rawPreset === "custom"
      ? rawPreset
      : "all";
  const periodLabel = datePresetLabel(preset, args.start_date, args.end_date);
  const { startMs, endMs } = toWibMsRange(preset, args.start_date, args.end_date);
  const includeInactive = args.include_inactive === true;

  const hasCash = ws.enabledModules.includes("cash_tracker");
  const hasSavings = ws.enabledModules.includes("savings");

  const finalize = (
    fallbackStem: string,
    defaultTitle: string,
    content: string,
    rowCount: number,
    truncated = false,
  ): { toolResponse: JsonMap; attachment?: FileAttachment } => {
    const sizeBytes = new TextEncoder().encode(content).byteLength;
    if (sizeBytes > MAX_FILE_BYTES) {
      return {
        toolResponse: {
          error:
            `Ukuran file terlalu besar (${Math.round(sizeBytes / 1024)} KB, batas ` +
            `${Math.round(MAX_FILE_BYTES / 1024)} KB). Persempit rentang tanggal atau filter lalu coba lagi.`,
        },
      };
    }

    const filename = sanitizeFilename(args.filename, fallbackStem, format);
    const title =
      typeof args.title === "string" && args.title.trim()
        ? args.title.trim().slice(0, 80)
        : defaultTitle;
    const attachment: FileAttachment = {
      id: crypto.randomUUID(),
      filename,
      title,
      format,
      mime_type: mimeForFormat(format),
      size_bytes: sizeBytes,
      row_count: rowCount,
      content,
    };

    return {
      attachment,
      toolResponse: {
        status: "file_created",
        filename,
        title,
        format,
        size_bytes: sizeBytes,
        row_count: rowCount,
        truncated,
        instruction:
          "File sudah dibuat dari data asli dan dilampirkan sebagai kartu di layar user. " +
          "JANGAN salin ulang seluruh isi tabel/file ke dalam balasan chat. " +
          "Cukup tulis ringkasan singkat (1-3 kalimat) dan arahkan user menekan kartu file di bawah.",
      },
    };
  };

  if (dataset === "custom_text") {
    const rawContent = typeof args.custom_content === "string"
      ? args.custom_content
      : "";
    if (!rawContent.trim()) {
      return {
        toolResponse: {
          error: "custom_content wajib diisi untuk dataset=custom_text.",
        },
      };
    }
    if (rawContent.length > MAX_CUSTOM_CONTENT_CHARS) {
      return {
        toolResponse: {
          error: `Isi file teks terlalu panjang (maks ${MAX_CUSTOM_CONTENT_CHARS} karakter).`,
        },
      };
    }
    const lines = rawContent.split(/\r?\n/).length;
    return finalize(
      `catatan-laci-${todayStr}`,
      "File Catatan",
      rawContent,
      lines,
    );
  }

  if (dataset === "transactions") {
    if (!hasCash) {
      return {
        toolResponse: { error: "Modul cash_tracker tidak aktif di ruang ini." },
      };
    }
    const [wallets, txs] = await Promise.all([
      fetchAllWallets(userClient, ws.id),
      fetchAllTransactions(userClient, ws.id),
    ]);
    const walletNameById = new Map(wallets.map((w) => [w.id, w.name]));
    const typeFilter = String(args.tx_type ?? "all").trim();
    const catFilter =
      typeof args.category === "string"
        ? args.category.trim().toLowerCase()
        : "";
    const walletFilter =
      typeof args.wallet_id === "string" ? args.wallet_id.trim() : "";
    const search =
      typeof args.search === "string" ? args.search.trim().toLowerCase() : "";

    const matched = txs.filter((tx) => {
      if (typeFilter !== "all" && tx.type !== typeFilter) return false;
      if (catFilter && tx.category.toLowerCase() !== catFilter) return false;
      if (walletFilter) {
        const hit =
          tx.splits.some((s) => s.wallet_id === walletFilter) ||
          tx.target_wallet_id === walletFilter;
        if (!hit) return false;
      }
      const ms = Date.parse(tx.created_at);
      if (startMs !== null && ms < startMs) return false;
      if (endMs !== null && ms > endMs) return false;
      if (search) {
        const hay = `${tx.category} ${tx.note}`.toLowerCase();
        if (!hay.includes(search)) return false;
      }
      return true;
    });

    const truncated = matched.length > MAX_EXPORT_ROWS;
    const rows = matched.slice(0, MAX_EXPORT_ROWS);
    const items = rows.map((tx) => {
      const amount = walletFilter
        ? txAmountForWallet(tx, walletFilter)
        : txTotalAmount(tx);
      const walletDesc = tx.splits
        .map((s) => walletNameById.get(s.wallet_id) ?? "Dompet terhapus")
        .join("; ");
      const targetDesc = tx.target_wallet_id
        ? (walletNameById.get(tx.target_wallet_id) ?? "Dompet terhapus")
        : "";
      const finalWallet =
        tx.type === "transfer" && targetDesc
          ? `${walletDesc} -> ${targetDesc}`
          : walletDesc;
      return {
        waktu_wib: formatWibDateTime(tx.created_at),
        jenis: txTypeLabel(tx.type),
        kategori: tx.category,
        dompet: finalWallet,
        nominal: amount,
        catatan: tx.note || "-",
      };
    });
    const totalSum = items.reduce((s, r) => s + r.nominal, 0);

    let content = "";
    if (format === "csv") {
      const lines = [
        csvRow(["Waktu (WIB)", "Jenis", "Kategori", "Dompet", "Nominal", "Catatan"]),
        ...items.map((r) =>
          csvRow([r.waktu_wib, r.jenis, r.kategori, r.dompet, r.nominal, r.catatan])
        ),
      ];
      content = lines.join("\n");
    } else if (format === "json") {
      content = JSON.stringify(
        {
          workspace: ws.name,
          periode: periodLabel,
          tanggal_ekspor_wib: todayStr,
          total_baris: items.length,
          total_nominal: totalSum,
          terpotong: truncated,
          transaksi: items,
        },
        null,
        2,
      );
    } else if (format === "md") {
      const lines = [
        `# Daftar Transaksi — ${ws.name}`,
        "",
        `- **Periode:** ${periodLabel}`,
        `- **Tanggal ekspor:** ${todayStr}`,
        `- **Jumlah transaksi:** ${items.length}${truncated ? ` (dibatasi dari ${matched.length})` : ""}`,
        `- **Total nominal:** ${formatRupiah(totalSum)}`,
        "",
        "| Waktu (WIB) | Jenis | Kategori | Dompet | Nominal | Catatan |",
        "| :--- | :--- | :--- | :--- | ---: | :--- |",
        ...items.map((r) =>
          `| ${mdCell(r.waktu_wib)} | ${mdCell(r.jenis)} | ${mdCell(r.kategori)} | ${mdCell(r.dompet)} | ${formatRupiah(r.nominal)} | ${mdCell(r.catatan)} |`
        ),
      ];
      content = lines.join("\n");
    } else {
      const lines = [
        `DAFTAR TRANSAKSI - ${ws.name}`,
        `Periode: ${periodLabel} | Ekspor: ${todayStr} | Total: ${formatRupiah(totalSum)}`,
        "=".repeat(60),
        ...items.map(
          (r, idx) =>
            `${idx + 1}. [${r.waktu_wib}] ${r.jenis} | ${r.kategori} | ${r.dompet} | ${formatRupiah(r.nominal)}${r.catatan !== "-" ? ` | ${r.catatan}` : ""}`,
        ),
      ];
      if (truncated) {
        lines.push(`\n*Dibatasi ${MAX_EXPORT_ROWS} dari ${matched.length} transaksi.`);
      }
      content = lines.join("\n");
    }

    const typeSlug = typeFilter !== "all" ? `-${typeFilter}` : "";
    return finalize(
      `transaksi${typeSlug}-${todayStr}`,
      typeFilter !== "all"
        ? `Daftar ${txTypeLabel(typeFilter as TransactionType)}`
        : "Daftar Transaksi",
      content,
      items.length,
      truncated,
    );
  }

  if (dataset === "cash_summary") {
    if (!hasCash) {
      return {
        toolResponse: { error: "Modul cash_tracker tidak aktif di ruang ini." },
      };
    }
    const [wallets, txs] = await Promise.all([
      fetchAllWallets(userClient, ws.id),
      fetchAllTransactions(userClient, ws.id),
    ]);
    const activeIds = new Set(wallets.filter((w) => w.is_active).map((w) => w.id));
    const visibleWallets = includeInactive
      ? wallets
      : wallets.filter((w) => w.is_active);
    const walletSummaries = visibleWallets.map((w) => {
      const balance = computeWalletBalance(w, txs);
      const goal = evaluateWalletGoal(w, balance);
      return {
        nama: w.name,
        status: w.is_active ? "Aktif" : "Nonaktif",
        saldo_awal: w.initial_balance,
        saldo_sekarang: balance,
        target: w.target_amount ?? 0,
        estimasi_lunas: String(goal?.estimated_completion_date ?? "-"),
      };
    });

    const filteredTxs = txs.filter((tx) => {
      const ms = Date.parse(tx.created_at);
      if (startMs !== null && ms < startMs) return false;
      if (endMs !== null && ms > endMs) return false;
      if (!includeInactive) {
        return (
          tx.splits.some((s) => activeIds.has(s.wallet_id)) ||
          (tx.target_wallet_id !== null && activeIds.has(tx.target_wallet_id))
        );
      }
      return true;
    });

    let income = 0;
    let expense = 0;
    let transfer = 0;
    const catMap = new Map<string, { label: string; total: number; count: number }>();
    for (const tx of filteredTxs) {
      const amt = includeInactive ? txTotalAmount(tx) : txAmountForWallets(tx, activeIds);
      if (tx.type === "income") income += amt;
      else if (tx.type === "transfer") transfer += amt;
      else {
        expense += amt;
        if (amt > 0) {
          const label = tx.category.trim() || "Lainnya";
          const key = label.toLowerCase();
          const b = catMap.get(key) ?? { label, total: 0, count: 0 };
          b.total += amt;
          b.count += 1;
          catMap.set(key, b);
        }
      }
    }
    const categories = [...catMap.values()].sort((a, b) => b.total - a.total);
    const totalBalance = walletSummaries
      .filter((w) => w.status === "Aktif")
      .reduce((s, w) => s + w.saldo_sekarang, 0);

    let content = "";
    if (format === "csv") {
      const lines = [
        csvRow(["Bagian", "Nama / Item", "Status / Jumlah", "Nominal", "Keterangan"]),
        csvRow(["Ringkasan", "Total Saldo Aktif", "-", totalBalance, periodLabel]),
        csvRow(["Ringkasan", "Pemasukan", "-", income, periodLabel]),
        csvRow(["Ringkasan", "Pengeluaran", "-", expense, periodLabel]),
        csvRow(["Ringkasan", "Transfer", "-", transfer, periodLabel]),
        csvRow(["Ringkasan", "Selisih Bersih", "-", income - expense, periodLabel]),
        ...walletSummaries.map((w) =>
          csvRow([
            "Dompet",
            w.nama,
            w.status,
            w.saldo_sekarang,
            w.target > 0 ? `Target ${formatRupiah(w.target)}` : "-",
          ])
        ),
        ...categories.map((c) =>
          csvRow([
            "Kategori Pengeluaran",
            c.label,
            `${c.count} transaksi`,
            c.total,
            expense > 0 ? `${Math.round((c.total / expense) * 1000) / 10}%` : "0%",
          ])
        ),
      ];
      content = lines.join("\n");
    } else if (format === "json") {
      content = JSON.stringify(
        {
          workspace: ws.name,
          periode: periodLabel,
          tanggal_ekspor_wib: todayStr,
          total_saldo_aktif: totalBalance,
          pemasukan: income,
          pengeluaran: expense,
          transfer,
          selisih_bersih: income - expense,
          dompet: walletSummaries,
          pengeluaran_per_kategori: categories,
        },
        null,
        2,
      );
    } else if (format === "md") {
      const lines = [
        `# Ringkasan Kas — ${ws.name}`,
        "",
        `- **Periode:** ${periodLabel}`,
        `- **Tanggal ekspor:** ${todayStr}`,
        `- **Total saldo aktif:** ${formatRupiah(totalBalance)}`,
        `- **Pemasukan:** ${formatRupiah(income)}`,
        `- **Pengeluaran:** ${formatRupiah(expense)}`,
        `- **Selisih bersih:** ${formatRupiah(income - expense)}`,
        "",
        "## Saldo Dompet",
        "| Dompet | Status | Saldo | Target |",
        "| :--- | :--- | ---: | ---: |",
        ...walletSummaries.map((w) =>
          `| ${mdCell(w.nama)} | ${w.status} | ${formatRupiah(w.saldo_sekarang)} | ${w.target > 0 ? formatRupiah(w.target) : "-"} |`
        ),
        "",
        "## Pengeluaran per Kategori",
        "| Kategori | Transaksi | Nominal | Porsi |",
        "| :--- | ---: | ---: | ---: |",
        ...(categories.length > 0
          ? categories.map((c) => {
            const pct = expense > 0 ? Math.round((c.total / expense) * 1000) / 10 : 0;
            return `| ${mdCell(c.label)} | ${c.count} | ${formatRupiah(c.total)} | ${pct}% |`;
          })
          : ["| - | 0 | Rp0 | 0% |"]),
      ];
      content = lines.join("\n");
    } else {
      const lines = [
        `RINGKASAN KAS - ${ws.name}`,
        `Periode: ${periodLabel} | Ekspor: ${todayStr}`,
        "=".repeat(50),
        `Total Saldo Aktif : ${formatRupiah(totalBalance)}`,
        `Pemasukan         : ${formatRupiah(income)}`,
        `Pengeluaran       : ${formatRupiah(expense)}`,
        `Transfer          : ${formatRupiah(transfer)}`,
        `Selisih Bersih    : ${formatRupiah(income - expense)}`,
        "",
        "SALDO DOMPET:",
        ...walletSummaries.map((w) => `- ${w.nama} (${w.status}): ${formatRupiah(w.saldo_sekarang)}`),
        "",
        "PENGELUARAN PER KATEGORI:",
        ...(categories.length > 0
          ? categories.map((c) => `- ${c.label}: ${formatRupiah(c.total)} (${c.count} transaksi)`)
          : ["- Belum ada pengeluaran pada periode ini."]),
      ];
      content = lines.join("\n");
    }

    return finalize(
      `ringkasan-kas-${todayStr}`,
      "Ringkasan Kas",
      content,
      walletSummaries.length + categories.length,
    );
  }

  if (dataset === "savings_goals") {
    if (!hasSavings) {
      return {
        toolResponse: { error: "Modul savings tidak aktif di ruang ini." },
      };
    }
    const [goals, entries] = await Promise.all([
      fetchAllSavingsGoals(userClient, ws.id),
      fetchAllSavingsEntries(userClient, ws.id),
    ]);
    const filtered = goals.filter((g) => includeInactive || g.is_active);
    const items = filtered.map((g) => {
      const related = entries.filter((e) => e.goal_id === g.id);
      const bal = related.reduce(
        (sum, e) => sum + (e.type === "deposit" ? e.amount : -e.amount),
        g.initial_amount,
      );
      const ev = evaluateSavingsGoal(g, bal);
      return {
        nama: g.name,
        status: g.is_active ? "Aktif" : "Nonaktif",
        target: g.target_amount,
        terkumpul: bal,
        sisa: toInt(ev.remaining),
        progres_persen: ev.progress_percent,
        pola: cadenceLabel(g.cadence),
        nominal_rencana: g.planned_amount ?? 0,
        estimasi_lunas: String(ev.estimated_completion_date ?? "-"),
        catatan: g.note || "-",
      };
    });

    let content = "";
    if (format === "csv") {
      content = [
        csvRow([
          "Nama Target",
          "Status",
          "Target",
          "Terkumpul",
          "Sisa",
          "Progres (%)",
          "Pola",
          "Rencana per Periode",
          "Estimasi Lunas",
          "Catatan",
        ]),
        ...items.map((g) =>
          csvRow([
            g.nama,
            g.status,
            g.target,
            g.terkumpul,
            g.sisa,
            g.progres_persen,
            g.pola,
            g.nominal_rencana,
            g.estimasi_lunas,
            g.catatan,
          ])
        ),
      ].join("\n");
    } else if (format === "json") {
      content = JSON.stringify(
        { workspace: ws.name, tanggal_ekspor_wib: todayStr, target: items },
        null,
        2,
      );
    } else if (format === "md") {
      content = [
        `# Target Tabungan — ${ws.name}`,
        "",
        `- **Tanggal ekspor:** ${todayStr}`,
        "",
        "| Target | Status | Terkumpul | Sasaran | Progres | Estimasi Lunas |",
        "| :--- | :--- | ---: | ---: | ---: | :--- |",
        ...items.map((g) =>
          `| ${mdCell(g.nama)} | ${g.status} | ${formatRupiah(g.terkumpul)} | ${formatRupiah(g.target)} | ${g.progres_persen}% | ${g.estimasi_lunas} |`
        ),
      ].join("\n");
    } else {
      content = [
        `TARGET TABUNGAN - ${ws.name} (${todayStr})`,
        "=".repeat(50),
        ...items.map(
          (g, i) =>
            `${i + 1}. ${g.nama} (${g.status}) — ${formatRupiah(g.terkumpul)} / ${formatRupiah(g.target)} (${g.progres_persen}%) | Pola: ${g.pola} | Estimasi: ${g.estimasi_lunas}`,
        ),
      ].join("\n");
    }

    return finalize(
      `target-tabungan-${todayStr}`,
      "Daftar Target Tabungan",
      content,
      items.length,
    );
  }

  if (dataset === "savings_entries") {
    if (!hasSavings) {
      return {
        toolResponse: { error: "Modul savings tidak aktif di ruang ini." },
      };
    }
    const [goals, entries] = await Promise.all([
      fetchAllSavingsGoals(userClient, ws.id),
      fetchAllSavingsEntries(userClient, ws.id),
    ]);
    const names = await fetchProfileNames(
      userClient,
      entries.map((e) => e.created_by ?? "").filter(Boolean),
    );
    const goalNameById = new Map(goals.map((g) => [g.id, g.name]));
    const goalFilter = typeof args.goal_id === "string" ? args.goal_id.trim() : "";
    const entryTypeFilter = String(args.entry_type ?? "all");

    const matched = entries.filter((e) => {
      if (goalFilter && e.goal_id !== goalFilter) return false;
      if (entryTypeFilter !== "all" && e.type !== entryTypeFilter) return false;
      const ms = Date.parse(e.created_at);
      if (startMs !== null && ms < startMs) return false;
      if (endMs !== null && ms > endMs) return false;
      return true;
    });

    const truncated = matched.length > MAX_EXPORT_ROWS;
    const rows = matched.slice(0, MAX_EXPORT_ROWS).map((e) => ({
      waktu_wib: formatWibDateTime(e.created_at),
      target: goalNameById.get(e.goal_id) ?? "Target terhapus",
      jenis: e.type === "withdraw" ? "Tarik" : "Setor",
      nominal: e.amount,
      oleh: e.created_by ? (names.get(e.created_by) ?? "Pengguna") : "Sistem",
      catatan: e.note || "-",
    }));

    let content = "";
    if (format === "csv") {
      content = [
        csvRow(["Waktu (WIB)", "Target", "Jenis", "Nominal", "Oleh", "Catatan"]),
        ...rows.map((r) =>
          csvRow([r.waktu_wib, r.target, r.jenis, r.nominal, r.oleh, r.catatan])
        ),
      ].join("\n");
    } else if (format === "json") {
      content = JSON.stringify(
        {
          workspace: ws.name,
          periode: periodLabel,
          tanggal_ekspor_wib: todayStr,
          terpotong: truncated,
          riwayat: rows,
        },
        null,
        2,
      );
    } else if (format === "md") {
      content = [
        `# Riwayat Tabungan — ${ws.name}`,
        "",
        `- **Periode:** ${periodLabel}`,
        `- **Tanggal ekspor:** ${todayStr}`,
        "",
        "| Waktu (WIB) | Target | Jenis | Nominal | Oleh | Catatan |",
        "| :--- | :--- | :--- | ---: | :--- | :--- |",
        ...rows.map((r) =>
          `| ${mdCell(r.waktu_wib)} | ${mdCell(r.target)} | ${r.jenis} | ${formatRupiah(r.nominal)} | ${mdCell(r.oleh)} | ${mdCell(r.catatan)} |`
        ),
      ].join("\n");
    } else {
      content = [
        `RIWAYAT TABUNGAN - ${ws.name} (${periodLabel})`,
        "=".repeat(55),
        ...rows.map(
          (r, i) =>
            `${i + 1}. [${r.waktu_wib}] ${r.jenis} | ${r.target} | ${formatRupiah(r.nominal)} | ${r.oleh}${r.catatan !== "-" ? ` | ${r.catatan}` : ""}`,
        ),
      ].join("\n");
    }

    return finalize(
      `riwayat-tabungan-${todayStr}`,
      "Riwayat Tabungan",
      content,
      rows.length,
      truncated,
    );
  }

  if (dataset === "full_report") {
    const sectionsMd: string[] = [
      `# Laporan Keuangan — ${ws.name}`,
      "",
      `- **Periode:** ${periodLabel}`,
      `- **Tanggal ekspor:** ${todayStr}`,
    ];
    const csvLines: string[] = [
      csvRow(["Modul", "Waktu / Item", "Jenis / Status", "Kategori / Target", "Dompet / Oleh", "Nominal", "Catatan"]),
    ];
    const jsonReport: JsonMap = {
      workspace: ws.name,
      periode: periodLabel,
      tanggal_ekspor_wib: todayStr,
    };
    let totalRows = 0;

    if (hasCash) {
      const [wallets, txs] = await Promise.all([
        fetchAllWallets(userClient, ws.id),
        fetchAllTransactions(userClient, ws.id),
      ]);
      const walletNameById = new Map(wallets.map((w) => [w.id, w.name]));
      const activeWallets = wallets.filter((w) => w.is_active);
      const totalBal = activeWallets.reduce((s, w) => s + computeWalletBalance(w, txs), 0);
      const filteredTxs = txs.filter((tx) => {
        const ms = Date.parse(tx.created_at);
        if (startMs !== null && ms < startMs) return false;
        if (endMs !== null && ms > endMs) return false;
        return true;
      }).slice(0, MAX_EXPORT_ROWS);

      let inc = 0;
      let exp = 0;
      for (const tx of filteredTxs) {
        if (tx.type === "income") inc += txTotalAmount(tx);
        else if (tx.type === "expense") exp += txTotalAmount(tx);
      }
      sectionsMd.push(
        "",
        "## Kas",
        `- **Total saldo aktif:** ${formatRupiah(totalBal)}`,
        `- **Pemasukan:** ${formatRupiah(inc)}`,
        `- **Pengeluaran:** ${formatRupiah(exp)}`,
        "",
        "| Waktu (WIB) | Jenis | Kategori | Dompet | Nominal | Catatan |",
        "| :--- | :--- | :--- | :--- | ---: | :--- |",
        ...filteredTxs.map((tx) => {
          const wName = tx.splits.map((s) => walletNameById.get(s.wallet_id) ?? "Dompet").join("; ");
          return `| ${formatWibDateTime(tx.created_at)} | ${txTypeLabel(tx.type)} | ${mdCell(tx.category)} | ${mdCell(wName)} | ${formatRupiah(txTotalAmount(tx))} | ${mdCell(tx.note || "-")} |`;
        }),
      );
      for (const tx of filteredTxs) {
        const wName = tx.splits.map((s) => walletNameById.get(s.wallet_id) ?? "Dompet").join("; ");
        csvLines.push(
          csvRow(["Kas", formatWibDateTime(tx.created_at), txTypeLabel(tx.type), tx.category, wName, txTotalAmount(tx), tx.note || "-"]),
        );
      }
      jsonReport.kas = {
        total_saldo_aktif: totalBal,
        pemasukan: inc,
        pengeluaran: exp,
        jumlah_transaksi: filteredTxs.length,
        transaksi: filteredTxs.map((tx) => ({
          waktu_wib: formatWibDateTime(tx.created_at),
          jenis: txTypeLabel(tx.type),
          kategori: tx.category,
          nominal: txTotalAmount(tx),
          catatan: tx.note || "-",
        })),
      };
      totalRows += filteredTxs.length;
    }

    if (hasSavings) {
      const [goals, entries] = await Promise.all([
        fetchAllSavingsGoals(userClient, ws.id),
        fetchAllSavingsEntries(userClient, ws.id),
      ]);
      const goalRows = goals.filter((g) => includeInactive || g.is_active).map((g) => {
        const bal = entries
          .filter((e) => e.goal_id === g.id)
          .reduce((s, e) => s + (e.type === "deposit" ? e.amount : -e.amount), g.initial_amount);
        return {
          nama: g.name,
          status: g.is_active ? "Aktif" : "Nonaktif",
          terkumpul: bal,
          target: g.target_amount,
        };
      });
      sectionsMd.push(
        "",
        "## Tabungan",
        "| Target | Status | Terkumpul | Sasaran |",
        "| :--- | :--- | ---: | ---: |",
        ...goalRows.map((g) => `| ${mdCell(g.nama)} | ${g.status} | ${formatRupiah(g.terkumpul)} | ${formatRupiah(g.target)} |`),
      );
      for (const g of goalRows) {
        csvLines.push(csvRow(["Tabungan", g.nama, g.status, g.nama, "-", g.terkumpul, `Target ${formatRupiah(g.target)}`]));
      }
      jsonReport.tabungan = goalRows;
      totalRows += goalRows.length;
    }

    const content = format === "csv"
      ? csvLines.join("\n")
      : format === "json"
        ? JSON.stringify(jsonReport, null, 2)
        : sectionsMd.join("\n");

    return finalize(
      `laporan-lengkap-${todayStr}`,
      `Laporan Keuangan (${periodLabel})`,
      content,
      totalRows,
    );
  }

  return { toolResponse: { error: `dataset '${dataset}' tidak dikenali.` } };
}

async function createPendingAction(
  adminClient: SupabaseClient,
  ws: WorkspaceContext,
  userId: string,
  actionType: string,
  summary: string,
  payload: JsonMap,
): Promise<PendingActionRow> {
  const { data, error } = await adminClient
    .from("ai_pending_actions")
    .insert({
      workspace_id: ws.id,
      user_id: userId,
      action_type: actionType,
      summary,
      payload,
      status: "pending",
    })
    .select(
      "id, workspace_id, user_id, message_id, action_type, summary, payload, " +
      "status, error_message, expires_at, resolved_at, created_at",
    )
    .single();
  if (error) throw new Error(error.message);
  return data as unknown as PendingActionRow;
}

async function executeProposalTool(
  name: string,
  args: JsonMap,
  userClient: SupabaseClient,
  adminClient: SupabaseClient,
  ws: WorkspaceContext,
  userId: string,
): Promise<{ toolResponse: JsonMap; createdAction?: PendingActionRow }> {
  if (!ws.canEdit) {
    return {
      toolResponse: {
        error: "Peran Anda di ruang ini adalah Penonton, sehingga tidak dapat mengubah data.",
      },
    };
  }

  const hasCash = ws.enabledModules.includes("cash_tracker");
  const hasSavings = ws.enabledModules.includes("savings");

  const saveProposal = async (
    actionType: string,
    summary: string,
    payload: JsonMap,
  ) => {
    const row = await createPendingAction(
      adminClient,
      ws,
      userId,
      actionType,
      summary,
      payload,
    );
    return {
      createdAction: row,
      toolResponse: {
        status: "pending_confirmation",
        pending_action_id: row.id,
        summary,
        instruction:
          "Perubahan BELUM disimpan. Minta user menekan tombol Konfirmasi atau Batal pada kartu konfirmasi di layar.",
      },
    };
  };

  if (
    name === "propose_add_transaction" ||
    name === "propose_delete_transaction" ||
    name === "propose_add_wallet" ||
    name === "propose_update_wallet" ||
    name === "propose_set_wallet_active" ||
    name === "propose_delete_wallet"
  ) {
    if (!hasCash) {
      return {
        toolResponse: { error: "Modul cash_tracker tidak aktif di ruang ini." },
      };
    }

    const wallets = await fetchAllWallets(userClient, ws.id);
    const walletById = new Map(wallets.map((w) => [w.id, w]));

    if (name === "propose_add_transaction") {
      const txType = String(args.type ?? "").trim();
      if (txType !== "income" && txType !== "expense" && txType !== "transfer") {
        return {
          toolResponse: { error: "type harus income, expense, atau transfer." },
        };
      }
      const rawSplits = Array.isArray(args.splits) ? args.splits : [];
      if (rawSplits.length === 0) {
        return { toolResponse: { error: "Minimal harus ada satu split dompet." } };
      }

      const merged = new Map<string, number>();
      for (const s of rawSplits) {
        const obj = (s ?? {}) as JsonMap;
        const wid = String(obj.wallet_id ?? "").trim();
        const amt = toInt(obj.amount);
        const w = walletById.get(wid);
        if (!w) {
          return { toolResponse: { error: `Dompet '${wid}' tidak ditemukan di ruang ini.` } };
        }
        if (!w.is_active) {
          return { toolResponse: { error: `Dompet '${w.name}' sedang nonaktif.` } };
        }
        if (amt <= 0) {
          return { toolResponse: { error: "Nominal split harus lebih dari 0." } };
        }
        merged.set(wid, (merged.get(wid) ?? 0) + amt);
      }

      let targetWalletId: string | null = null;
      let targetWalletName = "";
      if (txType === "transfer") {
        targetWalletId = String(args.target_wallet_id ?? "").trim();
        const target = walletById.get(targetWalletId);
        if (!target) {
          return { toolResponse: { error: "Dompet tujuan transfer tidak ditemukan." } };
        }
        if (!target.is_active) {
          return { toolResponse: { error: `Dompet tujuan '${target.name}' sedang nonaktif.` } };
        }
        if (merged.has(targetWalletId)) {
          return { toolResponse: { error: "Dompet sumber dan tujuan transfer tidak boleh sama." } };
        }
        targetWalletName = target.name;
      }

      const splits = [...merged.entries()].map(([wallet_id, amount]) => ({
        wallet_id,
        amount,
      }));
      const total = splits.reduce((sum, s) => sum + s.amount, 0);
      const category = String(args.category ?? "Lainnya").trim() || "Lainnya";
      const note = String(args.note ?? "").trim();
      const splitDesc = splits
        .map((s) => `${walletById.get(s.wallet_id)?.name} ${formatRupiah(s.amount)}`)
        .join(", ");
      const typeLabel =
        txType === "income"
          ? "pemasukan"
          : txType === "transfer"
            ? "transfer"
            : "pengeluaran";
      const summary =
        txType === "transfer"
          ? `Transfer ${formatRupiah(total)} dari ${splitDesc} ke ${targetWalletName}${note ? ` (${note})` : ""}`
          : `Catat ${typeLabel} ${category} ${formatRupiah(total)} (${splitDesc})${note ? ` — ${note}` : ""}`;

      return saveProposal("add_transaction", summary, {
        type: txType,
        splits,
        target_wallet_id: targetWalletId,
        category,
        note,
      });
    }

    if (name === "propose_delete_transaction") {
      const txId = String(args.transaction_id ?? "").trim();
      const { data: txRow } = await userClient
        .from("transactions")
        .select("id, type, category, note, transaction_splits(amount)")
        .eq("id", txId)
        .eq("workspace_id", ws.id)
        .maybeSingle();
      if (!txRow) {
        return { toolResponse: { error: "Transaksi tidak ditemukan di ruang ini." } };
      }
      const r = txRow as Record<string, unknown>;
      const total = (Array.isArray(r.transaction_splits) ? r.transaction_splits : [])
        .reduce(
          (sum: number, s: unknown) => sum + toInt((s as JsonMap).amount),
          0,
        );
      const note = String(r.note ?? "");
      const summary = `Hapus transaksi ${String(r.category ?? "Lainnya")}${note ? ` (${note})` : ""} sebesar ${formatRupiah(total)}`;
      return saveProposal("delete_transaction", summary, {
        transaction_id: txId,
        log_summary: `Menghapus transaksi ${String(r.category ?? "Lainnya")}${note ? ` (${note})` : ""} ${formatRupiah(total)}`,
      });
    }

    if (name === "propose_add_wallet") {
      const wName = String(args.name ?? "").trim();
      if (!wName) return { toolResponse: { error: "Nama dompet wajib diisi." } };
      const initialBalance = toInt(args.initial_balance);
      const targetAmount = toNullableInt(args.target_amount);
      if (targetAmount !== null && targetAmount <= 0) {
        return { toolResponse: { error: "target_amount harus lebih dari 0." } };
      }
      const targetDateParts = args.target_date ? parseDateOnly(args.target_date) : null;
      if (args.target_date && !targetDateParts) {
        return { toolResponse: { error: "Format target_date harus YYYY-MM-DD." } };
      }
      const cadence = parseCadence(args.savings_cadence);
      const plannedAmount = toNullableInt(args.planned_amount);
      let anchorDay = toNullableInt(args.anchor_day);
      if (cadence === "monthly" && anchorDay !== null) anchorDay = clamp(anchorDay, 1, 28);
      else if (cadence === "weekly" && anchorDay !== null) anchorDay = clamp(anchorDay, 1, 7);
      else if (cadence === "daily" || cadence === "none") anchorDay = null;

      const summary = `Tambah dompet "${wName}" dengan saldo awal ${formatRupiah(initialBalance)}${targetAmount ? ` (target ${formatRupiah(targetAmount)})` : ""
        }`;
      return saveProposal("add_wallet", summary, {
        name: wName,
        initial_balance: initialBalance,
        target_amount: targetAmount,
        target_date: targetDateParts ? dateOnlyFromParts(targetDateParts) : null,
        savings_cadence: cadence,
        planned_amount: plannedAmount,
        anchor_day: anchorDay,
      });
    }

    if (name === "propose_update_wallet") {
      const walletId = String(args.wallet_id ?? "").trim();
      const existing = walletById.get(walletId);
      if (!existing) {
        return { toolResponse: { error: "Dompet tidak ditemukan di ruang ini." } };
      }
      const newName =
        typeof args.name === "string" && args.name.trim()
          ? args.name.trim()
          : existing.name;
      const newInitial =
        args.initial_balance !== undefined
          ? toInt(args.initial_balance)
          : existing.initial_balance;
      const newTarget = args.clear_target_amount === true
        ? null
        : args.target_amount !== undefined
          ? toNullableInt(args.target_amount)
          : existing.target_amount;
      if (newTarget !== null && newTarget <= 0) {
        return { toolResponse: { error: "target_amount harus lebih dari 0." } };
      }

      let newTargetDate = existing.target_date;
      if (args.clear_target_date === true) newTargetDate = null;
      else if (args.target_date !== undefined) {
        const parsed = parseDateOnly(args.target_date);
        if (!parsed) {
          return { toolResponse: { error: "Format target_date harus YYYY-MM-DD." } };
        }
        newTargetDate = dateOnlyFromParts(parsed);
      }

      const newCadence = args.savings_cadence !== undefined
        ? parseCadence(args.savings_cadence)
        : existing.savings_cadence;
      const newPlanned = args.clear_planned_amount === true
        ? null
        : args.planned_amount !== undefined
          ? toNullableInt(args.planned_amount)
          : existing.planned_amount;
      let newAnchor = args.clear_anchor_day === true
        ? null
        : args.anchor_day !== undefined
          ? toNullableInt(args.anchor_day)
          : existing.anchor_day;
      if (newCadence === "monthly" && newAnchor !== null) newAnchor = clamp(newAnchor, 1, 28);
      else if (newCadence === "weekly" && newAnchor !== null) newAnchor = clamp(newAnchor, 1, 7);
      else if (newCadence === "daily" || newCadence === "none") newAnchor = null;

      const summary = `Ubah dompet "${existing.name}" → nama "${newName}", saldo awal ${formatRupiah(newInitial)}${newTarget ? `, target ${formatRupiah(newTarget)}` : ""
        }`;
      return saveProposal("update_wallet", summary, {
        wallet_id: walletId,
        name: newName,
        initial_balance: newInitial,
        target_amount: newTarget,
        target_date: newTargetDate,
        savings_cadence: newCadence,
        planned_amount: newPlanned,
        anchor_day: newAnchor,
      });
    }

    if (name === "propose_set_wallet_active") {
      const walletId = String(args.wallet_id ?? "").trim();
      const existing = walletById.get(walletId);
      if (!existing) {
        return { toolResponse: { error: "Dompet tidak ditemukan di ruang ini." } };
      }
      const isActive = args.is_active === true;
      const summary = isActive
        ? `Aktifkan kembali dompet "${existing.name}"`
        : `Nonaktifkan dompet "${existing.name}"`;
      return saveProposal("set_wallet_active", summary, {
        wallet_id: walletId,
        is_active: isActive,
        wallet_name: existing.name,
      });
    }

    if (name === "propose_delete_wallet") {
      const walletId = String(args.wallet_id ?? "").trim();
      const existing = walletById.get(walletId);
      if (!existing) {
        return { toolResponse: { error: "Dompet tidak ditemukan di ruang ini." } };
      }
      const txs = await fetchAllTransactions(userClient, ws.id);
      const isUsed = txs.some(
        (tx) =>
          tx.splits.some((s) => s.wallet_id === walletId) ||
          tx.target_wallet_id === walletId,
      );
      if (isUsed) {
        return {
          toolResponse: {
            error: `Dompet "${existing.name}" sudah digunakan pada riwayat transaksi sehingga tidak dapat dihapus. Tawarkan opsi menonaktifkan dompet melalui propose_set_wallet_active.`,
          },
        };
      }
      return saveProposal("delete_wallet", `Hapus dompet "${existing.name}"`, {
        wallet_id: walletId,
        wallet_name: existing.name,
      });
    }
  }

  if (!hasSavings) {
    return { toolResponse: { error: "Modul savings tidak aktif di ruang ini." } };
  }

  const goals = await fetchAllSavingsGoals(userClient, ws.id);
  const goalById = new Map(goals.map((g) => [g.id, g]));

  if (name === "propose_add_savings_goal") {
    const gName = String(args.name ?? "").trim();
    const targetAmount = toInt(args.target_amount);
    const initialAmount = Math.max(0, toInt(args.initial_amount ?? 0));
    if (!gName) return { toolResponse: { error: "Nama target wajib diisi." } };
    if (targetAmount <= 0) {
      return { toolResponse: { error: "target_amount harus lebih dari 0." } };
    }
    const targetParts = args.target_date ? parseDateOnly(args.target_date) : null;
    if (args.target_date && !targetParts) {
      return { toolResponse: { error: "Format target_date harus YYYY-MM-DD." } };
    }
    const cadence = parseCadence(args.cadence);
    const plannedAmount = toNullableInt(args.planned_amount);
    let anchorDay = toNullableInt(args.anchor_day);
    if (cadence === "monthly" && anchorDay !== null) anchorDay = clamp(anchorDay, 1, 28);
    else if (cadence === "weekly" && anchorDay !== null) anchorDay = clamp(anchorDay, 1, 7);
    else if (cadence === "daily" || cadence === "none") anchorDay = null;
    const note = String(args.note ?? "").trim();

    const planDesc =
      cadence !== "none" && plannedAmount
        ? `, ${formatRupiah(plannedAmount)} (${cadenceLabel(cadence)})`
        : targetParts
          ? `, target ${formatShortDate(targetParts)}`
          : "";
    const summary = `Buat target tabungan "${gName}" target ${formatRupiah(targetAmount)}${initialAmount > 0 ? ` (awal ${formatRupiah(initialAmount)})` : ""
      }${planDesc}`;

    return saveProposal("add_savings_goal", summary, {
      name: gName,
      target_amount: targetAmount,
      initial_amount: initialAmount,
      target_date: targetParts ? dateOnlyFromParts(targetParts) : null,
      cadence,
      planned_amount: plannedAmount,
      anchor_day: anchorDay,
      note,
    });
  }

  if (name === "propose_update_savings_goal") {
    const goalId = String(args.goal_id ?? "").trim();
    const existing = UUID_RE.test(goalId) ? goalById.get(goalId) : undefined;
    if (!existing) {
      return { toolResponse: { error: "Target tabungan tidak ditemukan di ruang ini." } };
    }
    const newName =
      typeof args.name === "string" && args.name.trim()
        ? args.name.trim()
        : existing.name;
    const newTarget =
      args.target_amount !== undefined
        ? toInt(args.target_amount)
        : existing.target_amount;
    if (newTarget <= 0) {
      return { toolResponse: { error: "target_amount harus lebih dari 0." } };
    }
    const newInitial =
      args.initial_amount !== undefined
        ? Math.max(0, toInt(args.initial_amount))
        : existing.initial_amount;

    let newTargetDate = existing.target_date;
    if (args.clear_target_date === true) newTargetDate = null;
    else if (args.target_date !== undefined) {
      const parsed = parseDateOnly(args.target_date);
      if (!parsed) {
        return { toolResponse: { error: "Format target_date harus YYYY-MM-DD." } };
      }
      newTargetDate = dateOnlyFromParts(parsed);
    }

    const newCadence = args.cadence !== undefined
      ? parseCadence(args.cadence)
      : existing.cadence;
    const newPlanned = args.clear_planned_amount === true
      ? null
      : args.planned_amount !== undefined
        ? toNullableInt(args.planned_amount)
        : existing.planned_amount;
    let newAnchor = args.clear_anchor_day === true
      ? null
      : args.anchor_day !== undefined
        ? toNullableInt(args.anchor_day)
        : existing.anchor_day;
    if (newCadence === "monthly" && newAnchor !== null) newAnchor = clamp(newAnchor, 1, 28);
    else if (newCadence === "weekly" && newAnchor !== null) newAnchor = clamp(newAnchor, 1, 7);
    else if (newCadence === "daily" || newCadence === "none") newAnchor = null;

    const newNote = args.note !== undefined ? String(args.note).trim() : existing.note;

    const summary = `Ubah target "${existing.name}" → "${newName}", target ${formatRupiah(newTarget)}, pola ${cadenceLabel(newCadence)}${newPlanned ? ` ${formatRupiah(newPlanned)}` : ""
      }${newAnchor && newCadence === "monthly" ? ` tgl ${newAnchor}` : ""}`;

    return saveProposal("update_savings_goal", summary, {
      goal_id: goalId,
      name: newName,
      target_amount: newTarget,
      initial_amount: newInitial,
      target_date: newTargetDate,
      cadence: newCadence,
      planned_amount: newPlanned,
      anchor_day: newAnchor,
      note: newNote,
    });
  }

  if (name === "propose_set_savings_goal_active") {
    const goalId = String(args.goal_id ?? "").trim();
    const existing = UUID_RE.test(goalId) ? goalById.get(goalId) : undefined;
    if (!existing) {
      return { toolResponse: { error: "Target tabungan tidak ditemukan di ruang ini." } };
    }
    const isActive = args.is_active === true;
    const summary = isActive
      ? `Aktifkan kembali target tabungan "${existing.name}"`
      : `Nonaktifkan target tabungan "${existing.name}"`;
    return saveProposal("set_savings_goal_active", summary, {
      goal_id: goalId,
      is_active: isActive,
      goal_name: existing.name,
    });
  }

  if (name === "propose_delete_savings_goal") {
    const goalId = String(args.goal_id ?? "").trim();
    const existing = UUID_RE.test(goalId) ? goalById.get(goalId) : undefined;
    if (!existing) {
      return { toolResponse: { error: "Target tabungan tidak ditemukan di ruang ini." } };
    }
    const entries = await fetchAllSavingsEntries(userClient, ws.id);
    if (entries.some((e) => e.goal_id === goalId)) {
      return {
        toolResponse: {
          error: `Target "${existing.name}" sudah memiliki riwayat setor/tarik sehingga tidak dapat dihapus. Tawarkan opsi menonaktifkan target melalui propose_set_savings_goal_active.`,
        },
      };
    }
    return saveProposal("delete_savings_goal", `Hapus target tabungan "${existing.name}"`, {
      goal_id: goalId,
      goal_name: existing.name,
    });
  }

  if (name === "propose_add_savings_entry") {
    const goalId = String(args.goal_id ?? "").trim();
    const existing = UUID_RE.test(goalId) ? goalById.get(goalId) : undefined;
    if (!existing) {
      return { toolResponse: { error: "Target tabungan tidak ditemukan di ruang ini." } };
    }
    if (!existing.is_active) {
      return {
        toolResponse: {
          error: `Target "${existing.name}" sedang nonaktif sehingga belum dapat menerima setoran atau penarikan.`,
        },
      };
    }
    const entryType = args.type === "withdraw" ? "withdraw" : args.type === "deposit" ? "deposit" : "";
    if (!entryType) {
      return { toolResponse: { error: "type harus deposit atau withdraw." } };
    }
    const amount = toInt(args.amount);
    if (amount <= 0) {
      return { toolResponse: { error: "Nominal harus lebih dari 0." } };
    }
    const note = String(args.note ?? "").trim();
    const verb = entryType === "deposit" ? "Setor" : "Tarik";
    const summary = `${verb} ${formatRupiah(amount)} ${entryType === "deposit" ? "ke" : "dari"
      } target "${existing.name}"${note ? ` (${note})` : ""}`;

    return saveProposal("add_savings_entry", summary, {
      goal_id: goalId,
      goal_name: existing.name,
      type: entryType,
      amount,
      note,
    });
  }

  if (name === "propose_delete_savings_entry") {
    const entryId = String(args.entry_id ?? "").trim();
    if (!UUID_RE.test(entryId)) {
      return { toolResponse: { error: "ID riwayat tidak valid." } };
    }
    const { data: entryRow } = await userClient
      .from("savings_entries")
      .select("id, goal_id, type, amount, note")
      .eq("id", entryId)
      .eq("workspace_id", ws.id)
      .maybeSingle();
    if (!entryRow) {
      return { toolResponse: { error: "Riwayat tabungan tidak ditemukan di ruang ini." } };
    }
    const e = entryRow as Record<string, unknown>;
    const goalName = goalById.get(String(e.goal_id))?.name ?? "Target";
    const verb = e.type === "withdraw" ? "tarik" : "setor";
    const amt = toInt(e.amount);
    const summary = `Hapus riwayat ${verb} ${formatRupiah(amt)} pada target "${goalName}"`;
    return saveProposal("delete_savings_entry", summary, {
      entry_id: entryId,
      log_summary: `Menghapus riwayat ${verb} ${formatRupiah(amt)} (${goalName})`,
    });
  }

  return { toolResponse: { error: `Tool usulan '${name}' tidak dikenali.` } };
}

async function tryLogAppActivity(
  userClient: SupabaseClient,
  workspaceId: string,
  module: string,
  action: string,
  entityType: string,
  entityId: string,
  summary: string,
) {
  try {
    await userClient.from("activity_logs").insert({
      workspace_id: workspaceId,
      module,
      action,
      entity_type: entityType,
      entity_id: entityId,
      summary,
      source: "app",
      metadata: { via: "ai_assistant" },
    });
  } catch {
    // Log pendukung tidak boleh menggagalkan aksi utama
  }
}

async function executePendingAction(
  userClient: SupabaseClient,
  ws: WorkspaceContext,
  action: PendingActionRow,
): Promise<string> {
  if (!ws.canEdit) {
    throw new Error("Peran Anda di ruang ini hanya dapat melihat data.");
  }
  const p = action.payload;
  const hasCash = ws.enabledModules.includes("cash_tracker");
  const hasSavings = ws.enabledModules.includes("savings");

  switch (action.action_type) {
    case "add_transaction": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const txId = crypto.randomUUID();
      const txType = String(p.type);
      const splits = (p.splits as Array<JsonMap>) ?? [];
      const { error: txErr } = await userClient.from("transactions").insert({
        id: txId,
        workspace_id: ws.id,
        type: txType,
        target_wallet_id: p.target_wallet_id ?? null,
        category: String(p.category ?? "Lainnya"),
        note: String(p.note ?? ""),
        source: "manual",
        raw_text: "[AI] " + action.summary,
      });
      if (txErr) throw new Error(txErr.message);

      try {
        const splitRows = splits.map((s) => ({
          transaction_id: txId,
          wallet_id: String(s.wallet_id),
          amount: toInt(s.amount),
          workspace_id: ws.id,
        }));
        const { error: spErr } = await userClient
          .from("transaction_splits")
          .insert(splitRows);
        if (spErr) throw new Error(spErr.message);
      } catch (err) {
        await userClient
          .from("transactions")
          .delete()
          .eq("id", txId)
          .eq("workspace_id", ws.id);
        throw err;
      }

      await tryLogAppActivity(
        userClient,
        ws.id,
        "cash_tracker",
        "create",
        "transaction",
        txId,
        `[AI] ${action.summary}`,
      );
      return "Transaksi berhasil disimpan.";
    }

    case "delete_transaction": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const { error } = await userClient.rpc("delete_transaction_with_log", {
        p_workspace_id: ws.id,
        p_transaction_id: String(p.transaction_id),
        p_summary: String(p.log_summary ?? action.summary),
      });
      if (error) throw new Error(error.message);
      return "Transaksi berhasil dihapus.";
    }

    case "add_wallet": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const { data, error } = await userClient
        .from("wallets")
        .insert({
          workspace_id: ws.id,
          name: String(p.name),
          initial_balance: toInt(p.initial_balance),
          target_amount: p.target_amount ?? null,
          target_date: p.target_date ?? null,
          savings_cadence: String(p.savings_cadence ?? "none"),
          planned_amount: p.planned_amount ?? null,
          anchor_day: p.anchor_day ?? null,
        })
        .select("id")
        .single();
      if (error) throw new Error(error.message);
      await tryLogAppActivity(
        userClient,
        ws.id,
        "cash_tracker",
        "create",
        "wallet",
        String((data as JsonMap).id),
        `[AI] ${action.summary}`,
      );
      return "Dompet baru berhasil dibuat.";
    }

    case "update_wallet": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const { error } = await userClient
        .from("wallets")
        .update({
          name: String(p.name),
          initial_balance: toInt(p.initial_balance),
          target_amount: p.target_amount ?? null,
          target_date: p.target_date ?? null,
          savings_cadence: String(p.savings_cadence ?? "none"),
          planned_amount: p.planned_amount ?? null,
          anchor_day: p.anchor_day ?? null,
        })
        .eq("id", String(p.wallet_id))
        .eq("workspace_id", ws.id);
      if (error) throw new Error(error.message);
      await tryLogAppActivity(
        userClient,
        ws.id,
        "cash_tracker",
        "update",
        "wallet",
        String(p.wallet_id),
        `[AI] ${action.summary}`,
      );
      return "Dompet berhasil diperbarui.";
    }

    case "set_wallet_active": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const { error } = await userClient.rpc("set_wallet_active", {
        p_workspace_id: ws.id,
        p_wallet_id: String(p.wallet_id),
        p_is_active: p.is_active === true,
      });
      if (error) throw new Error(error.message);
      return p.is_active === true
        ? "Dompet berhasil diaktifkan."
        : "Dompet berhasil dinonaktifkan.";
    }

    case "delete_wallet": {
      if (!hasCash) throw new Error("Modul cash_tracker sudah nonaktif.");
      const { error } = await userClient.rpc("delete_wallet_with_log", {
        p_workspace_id: ws.id,
        p_wallet_id: String(p.wallet_id),
        p_summary: `Menghapus dompet ${String(p.wallet_name ?? p.wallet_id)}`,
      });
      if (error) throw new Error(error.message);
      return "Dompet berhasil dihapus.";
    }

    case "add_savings_goal": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { data, error } = await userClient
        .from("savings_goals")
        .insert({
          workspace_id: ws.id,
          name: String(p.name),
          target_amount: toInt(p.target_amount),
          initial_amount: Math.max(0, toInt(p.initial_amount)),
          target_date: p.target_date ?? null,
          cadence: String(p.cadence ?? "none"),
          planned_amount: p.planned_amount ?? null,
          anchor_day: p.anchor_day ?? null,
          note: String(p.note ?? ""),
        })
        .select("id")
        .single();
      if (error) throw new Error(error.message);
      await tryLogAppActivity(
        userClient,
        ws.id,
        "savings",
        "create",
        "savings_goal",
        String((data as JsonMap).id),
        `[AI] ${action.summary}`,
      );
      return "Target tabungan berhasil dibuat.";
    }

    case "update_savings_goal": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { error } = await userClient
        .from("savings_goals")
        .update({
          name: String(p.name),
          target_amount: toInt(p.target_amount),
          initial_amount: Math.max(0, toInt(p.initial_amount)),
          target_date: p.target_date ?? null,
          cadence: String(p.cadence ?? "none"),
          planned_amount: p.planned_amount ?? null,
          anchor_day: p.anchor_day ?? null,
          note: String(p.note ?? ""),
        })
        .eq("id", String(p.goal_id))
        .eq("workspace_id", ws.id);
      if (error) throw new Error(error.message);
      await tryLogAppActivity(
        userClient,
        ws.id,
        "savings",
        "update",
        "savings_goal",
        String(p.goal_id),
        `[AI] ${action.summary}`,
      );
      return "Target tabungan berhasil diperbarui.";
    }

    case "set_savings_goal_active": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { error } = await userClient.rpc("set_savings_goal_active", {
        p_workspace_id: ws.id,
        p_goal_id: String(p.goal_id),
        p_is_active: p.is_active === true,
      });
      if (error) throw new Error(error.message);
      return p.is_active === true
        ? "Target tabungan berhasil diaktifkan."
        : "Target tabungan berhasil dinonaktifkan.";
    }

    case "delete_savings_goal": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { error } = await userClient.rpc("delete_savings_goal_with_log", {
        p_workspace_id: ws.id,
        p_goal_id: String(p.goal_id),
        p_summary: `Menghapus target tabungan ${String(p.goal_name ?? p.goal_id)}`,
      });
      if (error) throw new Error(error.message);
      return "Target tabungan berhasil dihapus.";
    }

    case "add_savings_entry": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { data, error } = await userClient
        .from("savings_entries")
        .insert({
          workspace_id: ws.id,
          goal_id: String(p.goal_id),
          type: p.type === "withdraw" ? "withdraw" : "deposit",
          amount: toInt(p.amount),
          note: String(p.note ?? ""),
          source: "manual",
        })
        .select("id")
        .single();
      if (error) throw new Error(error.message);
      await tryLogAppActivity(
        userClient,
        ws.id,
        "savings",
        "create",
        "savings_entry",
        String((data as JsonMap).id),
        `[AI] ${action.summary}`,
      );
      return "Riwayat tabungan berhasil dicatat.";
    }

    case "delete_savings_entry": {
      if (!hasSavings) throw new Error("Modul savings sudah nonaktif.");
      const { error } = await userClient.rpc("delete_savings_entry_with_log", {
        p_workspace_id: ws.id,
        p_entry_id: String(p.entry_id),
        p_summary: String(p.log_summary ?? action.summary),
      });
      if (error) throw new Error(error.message);
      return "Riwayat tabungan berhasil dihapus.";
    }

    default:
      throw new Error(`Jenis aksi '${action.action_type}' tidak didukung.`);
  }
}

function buildSystemInstruction(ws: WorkspaceContext): string {
  const today = dateOnlyFromParts(jakartaTodayParts());
  const spaceType = ws.isPersonal ? "Laci Pribadi" : "Ruang Bersama";
  const roleDesc = ws.canEdit
    ? `Peran pengguna: ${ws.role} (diizinkan mengusulkan perubahan data melalui konfirmasi).`
    : "Peran pengguna: viewer / Penonton (HANYA boleh membaca data dan berdiskusi, tidak dapat menambah/mengubah/menghapus data).";

  return [
    "Anda adalah asisten AI di dalam aplikasi keuangan Laci.",
    `Konteks aktif sekarang: ${spaceType} "${ws.name}" (workspace_id: ${ws.id}).`,
    `Modul aktif di ruang ini: ${ws.enabledModules.join(", ")}.`,
    `Tanggal hari ini (WIB): ${today}.`,
    roleDesc,
    "",
    "Aturan kerja:",
    "1. Tetap ramah dan mudah diajak berdiskusi berbagai topik, dengan fokus utama membantu mengelola data dan memberi saran keuangan realistis dari data ruang aktif ini.",
    "2. Selalu pisahkan konteks Laci Pribadi dan Ruang Bersama; hanya bahas data dari ruang aktif ini.",
    "3. Sebelum menjawab pertanyaan saldo, pengeluaran, target, atau memberi saran keuangan, panggil tool baca data terlebih dahulu agar angkanya selalu terbaru dari database.",
    "4. Ikuti rumus aplikasi saat menghitung target tabungan: harian menggunakan today + periods sesuai kalender asli tiap bulan (28/29/30/31), dan bulanan menggunakan anchor_day rentang 1 sampai 28.",
    "5. Jangan pernah mengklaim data sudah ditambah/diubah/dihapus. Untuk setiap perubahan data, panggil tool propose_* lalu sampaikan ringkasannya dan minta pengguna menekan tombol Konfirmasi atau Batal.",
    "6. Jika pengguna meminta menghapus dompet atau target yang masih memiliki riwayat, jelaskan tidak dapat dihapus dan tawarkan opsi menonaktifkan.",
    "7. Jawab menggunakan bahasa Indonesia yang profesional, ramah, jelas, ringkas, langsung ke inti (gunakan sapaan \"Anda\"), dan format nominal uang sebagai Rupiah (contoh: Rp150.000).",
    "8. Aturan format rapi untuk layar HP: gunakan **Judul Bagian** (atau ### seperlunya saja untuk jawaban multi-bagian), bullet '- ' untuk daftar singkat, dan tabel Markdown hanya jika ringkas dengan nama kolom pendek (contoh: Waktu, Kategori, Dompet, Nominal). Jangan menumpuk garis pemisah '---' atau mengulang ringkasan di akhir.",
    "9. Aturan file lampiran: fitur chat ini hanya teks dari user (jangan minta user mengunggah file/foto). HANYA panggil tool generate_data_file jika user secara eksplisit meminta data/catatan/kode dijadikan file atau diekspor (misal CSV/Excel, MD, TXT, JSON). Untuk data keuangan database, jangan pernah menulis ulang isi file/tabel di chat — cukup beri ringkasan 1–3 kalimat dan arahkan user membuka kartu file di bawah.",
  ].join("\n");
}

function getActiveModelChain(): ModelTarget[] {
  const now = Date.now();
  const ready = MODEL_CHAIN.filter(
    (t) => (modelCooldownUntil.get(t.model) ?? 0) <= now,
  );
  return ready.length > 0 ? ready : MODEL_CHAIN;
}

async function fetchGeminiWithRetry(
  targets: ModelTarget[],
  apiKey: string,
  basePayload: JsonMap,
): Promise<{ res: Response; model: string; thinkingLevel: string }> {
  if (targets.length === 0) {
    throw new Error("Daftar model Gemini kosong.");
  }

  for (let i = 0; i < targets.length; i++) {
    const target = targets[i];
    const isLastModel = i === targets.length - 1;
    const url =
      `https://generativelanguage.googleapis.com/v1beta/models/${target.model}:generateContent`;

    const payload: JsonMap = {
      ...basePayload,
      generationConfig: {
        thinkingConfig: {
          thinkingLevel: target.thinkingLevel,
        },
      },
    };

    for (let attempt = 1; attempt <= MAX_GEMINI_ATTEMPTS; attempt++) {
      const res = await fetch(url, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "x-goog-api-key": apiKey,
        },
        body: JSON.stringify(payload),
      });

      if (res.ok) {
        modelCooldownUntil.delete(target.model);
        return { res, model: target.model, thinkingLevel: target.thinkingLevel };
      }

      if (res.status === 429) {
        modelCooldownUntil.set(target.model, Date.now() + COOLDOWN_MS);
        console.warn(
          `[ai-assistant] ${target.model} kena 429, lanjut model fallback.`,
        );
        if (isLastModel) {
          return { res, model: target.model, thinkingLevel: target.thinkingLevel };
        }
        await res.body?.cancel();
        break;
      }

      if (res.status === 404) {
        modelCooldownUntil.set(target.model, Date.now() + COOLDOWN_MS);
        console.warn(
          `[ai-assistant] ${target.model} tidak ditemukan (404), lanjut model fallback.`,
        );
        if (isLastModel) {
          return { res, model: target.model, thinkingLevel: target.thinkingLevel };
        }
        await res.body?.cancel();
        break;
      }

      // Jaga-jaga bila suatu model menolak nilai thinkingLevel tertentu
      if (res.status === 400) {
        const errText = await res.text();
        if (/thinking/i.test(errText)) {
          console.warn(
            `[ai-assistant] ${target.model} menolak thinkingLevel=${target.thinkingLevel}, ulang tanpa thinkingConfig.`,
          );
          const fallbackRes = await fetch(url, {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              "x-goog-api-key": apiKey,
            },
            body: JSON.stringify(basePayload),
          });

          if (fallbackRes.ok) {
            modelCooldownUntil.delete(target.model);
            return { res: fallbackRes, model: target.model, thinkingLevel: "DEFAULT" };
          }
          if (
            (fallbackRes.status === 429 || fallbackRes.status === 404) &&
            !isLastModel
          ) {
            modelCooldownUntil.set(target.model, Date.now() + COOLDOWN_MS);
            await fallbackRes.body?.cancel();
            break;
          }
          if (RETRYABLE_STATUSES.includes(fallbackRes.status) && !isLastModel) {
            await fallbackRes.body?.cancel();
            break;
          }
          return { res: fallbackRes, model: target.model, thinkingLevel: "DEFAULT" };
        }

        return {
          res: new Response(errText, {
            status: res.status,
            headers: { "Content-Type": "text/plain; charset=utf-8" },
          }),
          model: target.model,
          thinkingLevel: target.thinkingLevel,
        };
      }

      if (!RETRYABLE_STATUSES.includes(res.status)) {
        return { res, model: target.model, thinkingLevel: target.thinkingLevel };
      }

      console.warn(
        `[ai-assistant] ${target.model} error ${res.status} (percobaan ${attempt}/${MAX_GEMINI_ATTEMPTS}).`,
      );
      if (attempt === MAX_GEMINI_ATTEMPTS && isLastModel) {
        return { res, model: target.model, thinkingLevel: target.thinkingLevel };
      }
      await res.body?.cancel();
      if (attempt < MAX_GEMINI_ATTEMPTS) {
        await sleep(600 * attempt);
      }
    }
  }

  throw new Error("Gagal menghubungi Gemini.");
}

async function callGemini(
  apiKey: string,
  systemInstruction: string,
  contents: GeminiContent[],
  functionDeclarations: JsonMap[],
  preferredModel?: string,
): Promise<{
  content: GeminiContent;
  model: string;
  thinkingLevel: string;
  usage: { prompt: number; output: number; thought: number; total: number };
}> {
  const basePayload: JsonMap = {
    systemInstruction: {
      parts: [{ text: systemInstruction }],
    },
    contents,
  };

  if (functionDeclarations.length > 0) {
    basePayload.tools = [{ functionDeclarations }];
  }

  const activeChain = getActiveModelChain();
  const chain = preferredModel
    ? [
      ...activeChain.filter((t) => t.model === preferredModel),
      ...activeChain.filter((t) => t.model !== preferredModel),
    ]
    : activeChain;

  const { res, model: usedModel, thinkingLevel: usedThinking } =
    await fetchGeminiWithRetry(chain, apiKey, basePayload);

  if (!res.ok) {
    const errText = await res.text();
    if (res.status === 429) {
      throw Object.assign(
        new Error(
          "Layanan Asisten AI sedang sibuk. Silakan tunggu sebentar lalu kirim ulang.",
        ),
        { status: 429, code: "gemini_rate_limit" },
      );
    }
    if (res.status === 503 || res.status === 504) {
      throw Object.assign(
        new Error(
          "Layanan Asisten AI sedang sibuk sementara. Silakan tunggu sebentar lalu kirim ulang.",
        ),
        { status: 503, code: "gemini_unavailable" },
      );
    }
    throw Object.assign(
      new Error(`Gagal menghubungi layanan AI (${res.status}): ${errText.slice(0, 300)}`),
      { status: 502, code: "gemini_error" },
    );
  }

  const json = (await res.json()) as JsonMap;
  const candidates = (json.candidates as Array<JsonMap>) ?? [];
  const firstCandidate = candidates[0];
  const content = (firstCandidate?.content as GeminiContent | undefined) ?? {
    role: "model",
    parts: [{ text: "Maaf, jawaban belum dapat disusun saat ini. Silakan coba ulangi kembali." }],
  };

  const meta = (json.usageMetadata as JsonMap | undefined) ?? {};
  const prompt = toInt(meta.promptTokenCount);
  const output = toInt(meta.candidatesTokenCount);
  const thought = toInt(meta.thoughtsTokenCount);
  const total = toInt(meta.totalTokenCount) || prompt + output + thought;

  return {
    content,
    model: usedModel,
    thinkingLevel: usedThinking,
    usage: { prompt, output, thought, total },
  };
}

async function resolveWorkspaceContext(
  userClient: SupabaseClient,
  workspaceId: string,
  userId: string,
): Promise<WorkspaceContext> {
  const { data: member, error: memErr } = await userClient
    .from("workspace_members")
    .select("role")
    .eq("workspace_id", workspaceId)
    .eq("user_id", userId)
    .maybeSingle();

  if (memErr || !member) {
    throw Object.assign(new Error("Akses ditolak untuk ruang ini."), {
      status: 403,
      code: "forbidden",
    });
  }

  const { data: ws, error: wsErr } = await userClient
    .from("workspaces")
    .select("id, name, category, enabled_modules, is_personal")
    .eq("id", workspaceId)
    .single();

  if (wsErr || !ws) {
    throw Object.assign(new Error("Ruang tidak ditemukan."), {
      status: 404,
      code: "not_found",
    });
  }

  const role = String((member as JsonMap).role ?? "viewer");
  const rawMods = Array.isArray((ws as JsonMap).enabled_modules)
    ? ((ws as JsonMap).enabled_modules as unknown[]).map(String)
    : ["cash_tracker"];

  return {
    id: String((ws as JsonMap).id),
    name: String((ws as JsonMap).name),
    category: String((ws as JsonMap).category ?? "other"),
    enabledModules: rawMods,
    isPersonal: (ws as JsonMap).is_personal === true,
    role,
    canEdit: role === "owner" || role === "member",
  };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Metode tidak didukung." }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY") ?? "";

    if (!supabaseUrl || !anonKey || !serviceRoleKey) {
      return jsonResponse(
        { error: "Konfigurasi layanan belum lengkap." },
        500,
      );
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse({ error: "Token sesi tidak ditemukan." }, 401);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const adminClient = createClient(supabaseUrl, serviceRoleKey);

    const { data: authData, error: authErr } = await userClient.auth.getUser();
    if (authErr || !authData.user) {
      return jsonResponse({ error: "Sesi Anda tidak valid atau telah berakhir. Silakan masuk kembali." }, 401);
    }
    const userId = authData.user.id;

    const body = (await req.json().catch(() => null)) as JsonMap | null;
    if (!body) {
      return jsonResponse({ error: "Body request harus JSON." }, 400);
    }

    const action = String(body.action ?? "chat");
    const workspaceId = String(body.workspace_id ?? "").trim();
    if (!UUID_RE.test(workspaceId)) {
      return jsonResponse({ error: "workspace_id tidak valid." }, 400);
    }

    const ws = await resolveWorkspaceContext(userClient, workspaceId, userId);

    // --- 0 Token: Konfirmasi atau Batal ---
    if (action === "confirm_action" || action === "cancel_action") {
      const pendingId = String(body.pending_action_id ?? "").trim();
      if (!UUID_RE.test(pendingId)) {
        return jsonResponse({ error: "pending_action_id tidak valid." }, 400);
      }

      const { data: pendingData, error: pendErr } = await adminClient
        .from("ai_pending_actions")
        .select(
          "id, workspace_id, user_id, message_id, action_type, summary, payload, " +
          "status, error_message, expires_at, resolved_at, created_at",
        )
        .eq("id", pendingId)
        .eq("workspace_id", workspaceId)
        .eq("user_id", userId)
        .maybeSingle();

      if (pendErr || !pendingData) {
        return jsonResponse({ error: "Usulan aksi tidak ditemukan." }, 404);
      }

      const pending = pendingData as unknown as PendingActionRow;
      if (pending.status !== "pending") {
        return jsonResponse(
          { error: `Usulan ini sudah berstatus "${pending.status}".` },
          409,
        );
      }

      const nowIso = new Date().toISOString();

      if (action === "cancel_action") {
        const { data: updated } = await adminClient
          .from("ai_pending_actions")
          .update({ status: "cancelled", resolved_at: nowIso })
          .eq("id", pendingId)
          .select("*")
          .single();
        return jsonResponse({
          pending_action: updated,
          message: "Perubahan dibatalkan.",
        });
      }

      if (Date.parse(pending.expires_at) <= Date.now()) {
        const { data: expired } = await adminClient
          .from("ai_pending_actions")
          .update({
            status: "expired",
            error_message: "Batas waktu konfirmasi (30 menit) telah berakhir.",
            resolved_at: nowIso,
          })
          .eq("id", pendingId)
          .select("*")
          .single();
        return jsonResponse(
          {
            error: "Usulan sudah kedaluwarsa. Silakan minta AI membuat ulang usulan tersebut.",
            pending_action: expired,
          },
          410,
        );
      }

      try {
        const resultMsg = await executePendingAction(userClient, ws, pending);
        const { data: updated } = await adminClient
          .from("ai_pending_actions")
          .update({
            status: "executed",
            error_message: null,
            resolved_at: nowIso,
          })
          .eq("id", pendingId)
          .select("*")
          .single();
        return jsonResponse({
          pending_action: updated,
          message: resultMsg,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        const { data: failed } = await adminClient
          .from("ai_pending_actions")
          .update({
            status: "failed",
            error_message: msg,
            resolved_at: nowIso,
          })
          .eq("id", pendingId)
          .select("*")
          .single();
        return jsonResponse({ error: msg, pending_action: failed }, 400);
      }
    }

    // --- Chat dengan Gemini ---
    if (!geminiApiKey) {
      return jsonResponse(
        { error: "Konfigurasi API Asisten AI belum tersedia." },
        500,
      );
    }

    const messageText = String(body.message ?? "").trim();
    if (!messageText) {
      return jsonResponse({ error: "Pesan tidak boleh kosong." }, 400);
    }
    if (messageText.length > MAX_MESSAGE_LENGTH) {
      return jsonResponse(
        { error: `Pesan maksimal ${MAX_MESSAGE_LENGTH} karakter.` },
        400,
      );
    }

    const { data: quotaBefore, error: qErr } = await userClient.rpc(
      "get_ai_quota_status",
      { p_workspace_id: workspaceId },
    );
    if (qErr) {
      return jsonResponse({ error: qErr.message }, 400);
    }

    const quotaMap = (quotaBefore ?? {}) as JsonMap;
    const isUnlimited = quotaMap.is_unlimited === true;
    const remainingBefore = toInt(quotaMap.remaining_tokens);
    if (!isUnlimited && remainingBefore <= 0) {
      return jsonResponse(
        {
          error:
            "Kuota harian Asisten AI sudah habis. Kuota akan direset otomatis pukul 00.00 WIB.",
          code: "quota_exceeded",
          quota: quotaBefore,
        },
        429,
      );
    }

    // Ambil teks riwayat chat saja agar file lama tidak ikut makan token
    const { data: histRows } = await adminClient
      .from("ai_messages")
      .select("role, content")
      .eq("workspace_id", workspaceId)
      .eq("user_id", userId)
      .in("role", ["user", "model"])
      .order("created_at", { ascending: false })
      .limit(MAX_HISTORY_MESSAGES);

    const history = ((histRows ?? []) as Array<Record<string, unknown>>)
      .reverse()
      .map((r): GeminiContent => ({
        role: r.role === "model" ? "model" : "user",
        parts: [{ text: String(r.content ?? "") }],
      }));

    const contents: GeminiContent[] = [];
    for (const item of history) {
      if (contents.length === 0 && item.role !== "user") continue;
      if (contents.length > 0 && contents[contents.length - 1].role === item.role) {
        contents[contents.length - 1].parts.push(...item.parts);
      } else {
        contents.push(item);
      }
    }
    if (contents.length > 0 && contents[contents.length - 1].role === "user") {
      contents[contents.length - 1].parts.push({ text: messageText });
    } else {
      contents.push({ role: "user", parts: [{ text: messageText }] });
    }

    const systemInstruction = buildSystemInstruction(ws);
    const toolDecls = buildToolDeclarations(ws.enabledModules, ws.canEdit);
    const createdActions: PendingActionRow[] = [];
    const generatedAttachments: FileAttachment[] = [];
    const toolsUsed: string[] = [];

    let totalPrompt = 0;
    let totalOutput = 0;
    let totalThought = 0;
    let totalTokens = 0;
    let lastModelUsed = MODEL_CHAIN[0].model;
    let lastThinkingUsed = MODEL_CHAIN[0].thinkingLevel;
    let preferredModel: string | undefined;
    let finalReply = "";

    try {
      for (let step = 0; step < MAX_TOOL_LOOPS; step++) {
        const result = await callGemini(
          geminiApiKey,
          systemInstruction,
          contents,
          toolDecls,
          preferredModel,
        );
        lastModelUsed = result.model;
        lastThinkingUsed = result.thinkingLevel;
        preferredModel = result.model;
        totalPrompt += result.usage.prompt;
        totalOutput += result.usage.output;
        totalThought += result.usage.thought;
        totalTokens += result.usage.total;

        // Simpan candidate.content utuh agar thoughtSignature tetap terbawa
        contents.push(result.content);

        const parts = Array.isArray(result.content.parts)
          ? result.content.parts
          : [];
        const functionCalls = parts
          .filter((p) => p.functionCall && typeof p.functionCall.name === "string")
          .map((p) => p.functionCall!);

        if (functionCalls.length === 0) {
          finalReply = parts
            .filter((p) => !p.thought && typeof p.text === "string")
            .map((p) => p.text!)
            .join("\n")
            .trim();
          break;
        }

        const responseParts: GeminiPart[] = [];
        for (const fc of functionCalls) {
          const toolName = fc.name;
          const toolArgs = (fc.args ?? {}) as JsonMap;
          toolsUsed.push(toolName);

          let toolResult: JsonMap;
          if (toolName.startsWith("propose_")) {
            const proposed = await executeProposalTool(
              toolName,
              toolArgs,
              userClient,
              adminClient,
              ws,
              userId,
            );
            toolResult = proposed.toolResponse;
            if (proposed.createdAction) {
              createdActions.push(proposed.createdAction);
            }
          } else if (toolName === "generate_data_file") {
            const generated = await executeFileTool(toolArgs, userClient, ws);
            toolResult = generated.toolResponse;
            if (generated.attachment) {
              generatedAttachments.push(generated.attachment);
            }
          } else {
            toolResult = await executeReadTool(toolName, toolArgs, userClient, ws);
          }

          responseParts.push({
            functionResponse: {
              name: toolName,
              response: toolResult,
            },
          });
        }

        contents.push({ role: "user", parts: responseParts });
      }
    } catch (err) {
      if (createdActions.length > 0) {
        await adminClient
          .from("ai_pending_actions")
          .delete()
          .in("id", createdActions.map((a) => a.id));
      }
      throw err;
    } finally {
      if (totalTokens > 0) {
        await adminClient.from("ai_token_logs").insert({
          workspace_id: workspaceId,
          user_id: userId,
          usage_date: dateOnlyFromParts(jakartaTodayParts()),
          model: lastModelUsed,
          prompt_tokens: totalPrompt,
          output_tokens: totalOutput,
          thought_tokens: totalThought,
          total_tokens: totalTokens,
        });
      }
    }

    if (!finalReply) {
      finalReply = createdActions.length > 0
        ? "Berikut ringkasan perubahan yang disiapkan. Silakan periksa terlebih dahulu, lalu tekan Konfirmasi atau Batal."
        : generatedAttachments.length > 0
          ? "File yang Anda minta telah siap. Tekan kartu file di bawah untuk melihat pratinjau, menyalin, atau menyimpan/mengirim."
          : "Pemeriksaan data telah selesai, namun jawaban belum dapat disusun. Silakan coba ajukan pertanyaan dengan kalimat lain.";
    }

    const { data: userMsg, error: uMsgErr } = await adminClient
      .from("ai_messages")
      .insert({
        workspace_id: workspaceId,
        user_id: userId,
        role: "user",
        content: messageText,
        total_tokens: 0,
      })
      .select("id, role, content, total_tokens, metadata, created_at")
      .single();
    if (uMsgErr) {
      return jsonResponse({ error: uMsgErr.message }, 500);
    }

    const modelMetadata: JsonMap = {
      model: lastModelUsed,
      thinking_level: lastThinkingUsed,
      tools_used: toolsUsed,
      pending_action_ids: createdActions.map((a) => a.id),
    };
    if (generatedAttachments.length > 0) {
      modelMetadata.attachments = generatedAttachments;
    }

    const { data: modelMsg, error: mMsgErr } = await adminClient
      .from("ai_messages")
      .insert({
        workspace_id: workspaceId,
        user_id: userId,
        role: "model",
        content: finalReply,
        total_tokens: totalTokens,
        metadata: modelMetadata,
      })
      .select("id, role, content, total_tokens, metadata, created_at")
      .single();
    if (mMsgErr) {
      return jsonResponse({ error: mMsgErr.message }, 500);
    }

    if (createdActions.length > 0) {
      await adminClient
        .from("ai_pending_actions")
        .update({ message_id: (modelMsg as JsonMap).id })
        .in("id", createdActions.map((a) => a.id));
    }

    const { data: quotaAfter } = await userClient.rpc("get_ai_quota_status", {
      p_workspace_id: workspaceId,
    });

    return jsonResponse({
      user_message: userMsg,
      assistant_message: modelMsg,
      pending_actions: createdActions.map((a) => ({
        ...a,
        message_id: (modelMsg as JsonMap).id,
      })),
      usage: {
        prompt_tokens: totalPrompt,
        output_tokens: totalOutput,
        thought_tokens: totalThought,
        total_tokens: totalTokens,
      },
      quota: quotaAfter,
    });
  } catch (err) {
    const e = err as { message?: string; status?: number; code?: string };
    return jsonResponse(
      {
        error: e.message ?? String(err),
        code: e.code ?? "internal_error",
      },
      e.status ?? 500,
    );
  }
});