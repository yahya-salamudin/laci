import 'dotenv/config';
import { randomUUID } from 'node:crypto';
import * as baileys from '@whiskeysockets/baileys';
import { createClient } from '@supabase/supabase-js';
import pino from 'pino';
import qrcode from 'qrcode-terminal';

const makeWASocket = baileys.makeWASocket ?? baileys.default;
const {
    useMultiFileAuthState,
    DisconnectReason,
    fetchLatestBaileysVersion,
} = baileys;

const SUPABASE_URL = process.env.SUPABASE_URL?.trim();
const SUPABASE_KEY =
    process.env.SUPABASE_SERVICE_ROLE_KEY?.trim() ||
    process.env.SUPABASE_KEY?.trim();

if (!SUPABASE_URL || !SUPABASE_KEY || SUPABASE_KEY.includes('TEMPEL_')) {
    console.error(
        'Isi SUPABASE_URL dan SUPABASE_SERVICE_ROLE_KEY (atau SUPABASE_KEY) di file .env terlebih dahulu.',
    );
    process.exit(1);
}

if (SUPABASE_KEY.startsWith('sb_publishable_')) {
    console.error(
        'Kunci yang digunakan masih publishable key. Ganti dengan Secret key (sb_secret_...) atau service_role key agar bot dapat mengakses data dengan benar.',
    );
    process.exit(1);
}

const supabase = createClient(SUPABASE_URL, SUPABASE_KEY, {
    auth: {
        autoRefreshToken: false,
        persistSession: false,
    },
});

const REPLY_PREFIX = '[Laci]';
const TIME_ZONE = 'Asia/Jakarta';
const MONTHS_ID = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];
const WEEKDAYS_ID = [
    'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu',
];

const PAGE_SIZE = 1000;
const botStartSec = Math.floor(Date.now() / 1000) - 2;
const botSentIds = new Set();
const processedIds = new Set();

function rememberId(set, id, maxSize = 300) {
    if (!id) return;
    set.add(id);
    if (set.size > maxSize) {
        const oldest = set.values().next().value;
        set.delete(oldest);
    }
}

function normalizeJid(raw) {
    if (!raw || typeof raw !== 'string') return '';
    return raw.trim().replace(/:\d+@/, '@');
}

function normalizeName(raw) {
    if (!raw || typeof raw !== 'string') return '';
    return raw.trim().toLowerCase().replace(/\s+/g, ' ');
}

function getSenderCandidates(msg, sock) {
    const remoteJid = msg.key?.remoteJid || '';
    const isGroup = remoteJid.endsWith('@g.us');
    const candidates = [];

    const push = (value) => {
        const normalized = normalizeJid(value);
        if (normalized && !candidates.includes(normalized)) {
            candidates.push(normalized);
        }
    };

    if (isGroup) {
        // Baileys baru terkadang menaruh LID di participant dan nomor di participantAlt
        push(msg.key?.participantAlt);
        push(msg.key?.participant);
        if (msg.key?.fromMe) {
            push(sock?.user?.id);
            push(sock?.user?.lid);
        }
    } else {
        if (msg.key?.fromMe) {
            push(sock?.user?.id);
            push(sock?.user?.lid);
        } else {
            push(msg.key?.remoteJidAlt);
            push(remoteJid);
        }
    }

    return candidates;
}

function formatRupiah(amount) {
    const isNegative = amount < 0;
    const digits = Math.abs(Math.round(amount)).toString();
    const formatted = digits.replace(/\B(?=(\d{3})+(?!\d))/g, '.');
    return `${isNegative ? '-' : ''}Rp${formatted}`;
}

function capitalize(text) {
    if (!text) return 'Lainnya';
    return text.charAt(0).toUpperCase() + text.slice(1);
}

function roleLabel(role) {
    if (role === 'owner') return 'Pemilik';
    if (role === 'viewer') return 'Penonton';
    return 'Anggota';
}

function spaceWord(workspace) {
    return workspace?.is_personal ? 'laci' : 'ruang';
}

function savingsLabel(workspace) {
    return workspace?.is_personal ? 'Target Tabungan' : 'Tabungan Bersama';
}

function getEnabledModules(workspace) {
    const mods = workspace?.enabled_modules;
    if (Array.isArray(mods) && mods.length > 0) {
        return mods;
    }
    return ['cash_tracker'];
}

function moduleDisplayName(modId, isPersonal) {
    switch (modId) {
        case 'cash_tracker':
            return 'Cash Tracker';
        case 'savings':
            return isPersonal ? 'Target Tabungan' : 'Tabungan Bersama';
        case 'files':
            return 'File Bersama';
        case 'notes':
            return 'Catatan & Link';
        case 'inventory':
            return 'Inventaris & Stok';
        default:
            return modId;
    }
}

function cadenceLabel(cadence) {
    switch (cadence) {
        case 'daily':
            return 'Harian';
        case 'weekly':
            return 'Mingguan';
        case 'monthly':
            return 'Bulanan';
        case 'none':
        default:
            return 'Bebas';
    }
}

function cadenceUnit(cadence) {
    switch (cadence) {
        case 'daily':
            return 'hari';
        case 'weekly':
            return 'minggu';
        case 'monthly':
            return 'bulan';
        case 'none':
        default:
            return 'periode';
    }
}

function weekdayName(isoWeekday) {
    const clamped = Math.min(Math.max(Number(isoWeekday) || 1, 1), 7);
    return WEEKDAYS_ID[clamped - 1];
}

function getWibToday() {
    const parts = new Intl.DateTimeFormat('en-CA', {
        timeZone: TIME_ZONE,
        year: 'numeric',
        month: '2-digit',
        day: '2-digit',
    }).formatToParts(new Date());

    const get = (type) => Number(parts.find((p) => p.type === type)?.value || 0);
    return { year: get('year'), month: get('month'), day: get('day') };
}

function parseDateOnly(raw) {
    if (!raw || typeof raw !== 'string') return null;
    const match = raw.match(/^(\d{4})-(\d{2})-(\d{2})/);
    if (!match) return null;
    return {
        year: Number(match[1]),
        month: Number(match[2]),
        day: Number(match[3]),
    };
}

function toUtcMs(dateObj) {
    return Date.UTC(dateObj.year, dateObj.month - 1, dateObj.day);
}

function fromUtcDate(utcDate) {
    return {
        year: utcDate.getUTCFullYear(),
        month: utcDate.getUTCMonth() + 1,
        day: utcDate.getUTCDate(),
    };
}

function compareDates(a, b) {
    return toUtcMs(a) - toUtcMs(b);
}

function addDays(base, days) {
    const dt = new Date(toUtcMs(base));
    dt.setUTCDate(dt.getUTCDate() + days);
    return fromUtcDate(dt);
}

function addMonthsSafe(base, months, desiredDay) {
    const totalMonths = base.month - 1 + months;
    const year = base.year + Math.floor(totalMonths / 12);
    const month = (totalMonths % 12) + 1;
    const lastDay = new Date(Date.UTC(year, month, 0)).getUTCDate();
    const targetDay = desiredDay != null ? Number(desiredDay) : base.day;
    const day = Math.min(Math.max(targetDay, 1), lastDay);
    return { year, month, day };
}

function nextWeeklyDate(today, anchorWeekday) {
    const targetDay = Math.min(Math.max(Number(anchorWeekday) || 1, 1), 7);
    const jsDay = new Date(toUtcMs(today)).getUTCDay();
    const isoWeekday = jsDay === 0 ? 7 : jsDay;
    const diff = (targetDay - isoWeekday + 7) % 7;
    return addDays(today, diff);
}

function nextMonthlyDate(today, anchorDay) {
    const candidate = addMonthsSafe(today, 0, anchorDay);
    if (compareDates(candidate, today) >= 0) return candidate;
    return addMonthsSafe(today, 1, anchorDay);
}

function formatShortDate(dateObj) {
    return `${dateObj.day} ${MONTHS_ID[dateObj.month - 1]} ${dateObj.year}`;
}

function parseAmount(raw) {
    if (!raw) return null;
    const cleaned = raw.trim().toLowerCase().replace(/^rp/, '');
    const match = cleaned.match(/^([\d.,]+)(jt|juta|k|rb|ribu)?$/);
    if (!match) return null;

    let numStr = match[1];
    const unit = match[2] || '';

    if (unit) {
        numStr = numStr.replace(',', '.');
        const value = Number(numStr);
        if (!Number.isFinite(value) || value <= 0) return null;
        const multiplier = unit === 'jt' || unit === 'juta' ? 1_000_000 : 1_000;
        return Math.round(value * multiplier);
    }

    if (/^\d{1,3}(\.\d{3})+$/.test(numStr)) {
        numStr = numStr.replace(/\./g, '');
    } else if (/^\d{1,3}(,\d{3})+$/.test(numStr)) {
        numStr = numStr.replace(/,/g, '');
    } else if (numStr.includes('.') || numStr.includes(',')) {
        return null;
    }

    const value = Number(numStr);
    if (!Number.isInteger(value) || value <= 0) return null;
    return value;
}

function matchNamedItemAt(tokens, startIndex, items) {
    const sorted = [...items].sort(
        (a, b) => b.name.trim().length - a.name.trim().length,
    );
    for (const item of sorted) {
        const words = item.name.trim().toLowerCase().split(/\s+/);
        if (startIndex + words.length > tokens.length) continue;
        let matched = true;
        for (let i = 0; i < words.length; i++) {
            if (tokens[startIndex + i].toLowerCase() !== words[i]) {
                matched = false;
                break;
            }
        }
        if (matched) {
            return { item, nextIndex: startIndex + words.length };
        }
    }
    return null;
}

function matchWalletAt(tokens, startIndex, wallets) {
    const matched = matchNamedItemAt(tokens, startIndex, wallets);
    if (!matched) return null;
    return { wallet: matched.item, nextIndex: matched.nextIndex };
}

function findByExactName(items, rawQuery) {
    const target = normalizeName(rawQuery);
    if (!target) return null;
    return items.find((item) => normalizeName(item.name) === target) || null;
}

// Singkatan huruf depan khusus target tabungan (>= 2 kata), contoh: "HP Gaming" -> "hg"
function getGoalInitials(name) {
    if (!name || typeof name !== 'string') return null;
    const words = name
        .trim()
        .split(/[\s\-_/]+/)
        .map((w) => w.replace(/[^a-z0-9]/gi, ''))
        .filter(Boolean);
    if (words.length < 2) return null;
    return words.map((w) => w[0].toLowerCase()).join('');
}

function buildGoalAcronymMap(goals) {
    const map = new Map();
    for (const goal of goals) {
        const abbr = getGoalInitials(goal.name);
        if (!abbr) continue;
        if (!map.has(abbr)) map.set(abbr, []);
        map.get(abbr).push(goal);
    }
    return map;
}

function formatGoalNames(goals) {
    const acronymMap = buildGoalAcronymMap(goals);
    const fullNames = new Set(goals.map((g) => normalizeName(g.name)));
    return goals
        .map((g) => {
            const abbr = getGoalInitials(g.name);
            const isUniqueAbbr =
                abbr && acronymMap.get(abbr)?.length === 1 && !fullNames.has(abbr);
            return isUniqueAbbr ? `${g.name} (${abbr.toUpperCase()})` : g.name;
        })
        .join(', ');
}

function matchGoalAt(tokens, startIndex, goals) {
    const fullMatch = matchNamedItemAt(tokens, startIndex, goals);
    if (fullMatch) {
        return { goal: fullMatch.item, nextIndex: fullMatch.nextIndex, error: null };
    }

    const firstToken = tokens[startIndex]?.toLowerCase();
    if (!firstToken) return null;

    const acronymMap = buildGoalAcronymMap(goals);
    const matches = acronymMap.get(firstToken);
    if (matches && matches.length === 1) {
        return { goal: matches[0], nextIndex: startIndex + 1, error: null };
    }
    if (matches && matches.length > 1) {
        const clashNames = matches.map((g) => g.name).join(', ');
        return {
            goal: null,
            nextIndex: startIndex + 1,
            error: `Singkatan "${tokens[startIndex].toUpperCase()}" bentrok antara: ${clashNames}. Silakan tulis nama lengkap target.`,
        };
    }

    return null;
}

function findGoalByQuery(goals, rawQuery) {
    const target = normalizeName(rawQuery);
    if (!target) return { goal: null, error: null };

    const exact = goals.find((g) => normalizeName(g.name) === target);
    if (exact) return { goal: exact, error: null };

    const acronymMap = buildGoalAcronymMap(goals);
    const matches = acronymMap.get(target);
    if (matches && matches.length === 1) {
        return { goal: matches[0], error: null };
    }
    if (matches && matches.length > 1) {
        const clashNames = matches.map((g) => g.name).join(', ');
        return {
            goal: null,
            error: `Singkatan "${rawQuery.trim().toUpperCase()}" bentrok antara: ${clashNames}. Silakan tulis nama lengkap target.`,
        };
    }

    return { goal: null, error: null };
}

function parseCashCommand(text, wallets, wsWord) {
    const tokens = text.trim().split(/\s+/);
    if (tokens.length === 0) return null;

    if (wallets.length === 0) {
        return {
            error: `Belum ada dompet di ${wsWord} ini. Silakan tambahkan dompet terlebih dahulu melalui aplikasi Laci.`,
        };
    }

    const firstToken = tokens[0];
    const lowerFirst = firstToken.toLowerCase();

    if (firstToken.startsWith('-') && firstToken.length > 1) {
        const totalAmount = parseAmount(firstToken.slice(1));
        if (!totalAmount) return null;

        const firstWallet = matchWalletAt(tokens, 1, wallets);
        if (!firstWallet) {
            const names = wallets.map((w) => w.name).join(', ');
            return { error: `Dompet tidak dikenali. Dompet aktif: ${names}` };
        }

        const splits = [];
        let restIndex = firstWallet.nextIndex;
        const maybeFirstSplit = parseAmount(tokens[firstWallet.nextIndex]);

        if (maybeFirstSplit === null) {
            splits.push({ wallet: firstWallet.wallet, amount: totalAmount });
        } else {
            splits.push({ wallet: firstWallet.wallet, amount: maybeFirstSplit });
            const usedIds = new Set([firstWallet.wallet.id]);
            let idx = firstWallet.nextIndex + 1;

            while (idx < tokens.length) {
                const nextWallet = matchWalletAt(tokens, idx, wallets);
                if (!nextWallet) break;

                const splitAmount = parseAmount(tokens[nextWallet.nextIndex]);
                if (splitAmount === null) {
                    return { error: `Nominal untuk ${nextWallet.wallet.name} belum diisi.` };
                }
                if (usedIds.has(nextWallet.wallet.id)) {
                    return { error: `Dompet ${nextWallet.wallet.name} tertulis lebih dari sekali.` };
                }

                splits.push({ wallet: nextWallet.wallet, amount: splitAmount });
                usedIds.add(nextWallet.wallet.id);
                idx = nextWallet.nextIndex + 1;
            }

            const splitTotal = splits.reduce((sum, s) => sum + s.amount, 0);
            if (splitTotal !== totalAmount) {
                return {
                    error: `Total split ${formatRupiah(splitTotal)} tidak sama dengan total ${formatRupiah(totalAmount)}.`,
                };
            }
            restIndex = idx;
        }

        const category = restIndex < tokens.length ? capitalize(tokens[restIndex]) : 'Lainnya';
        const note = restIndex + 1 < tokens.length ? tokens.slice(restIndex + 1).join(' ') : '';
        return { type: 'expense', splits, targetWalletId: null, category, note };
    }

    if (firstToken.startsWith('+') && firstToken.length > 1) {
        const amount = parseAmount(firstToken.slice(1));
        if (!amount) return null;

        const walletMatch = matchWalletAt(tokens, 1, wallets);
        if (!walletMatch) {
            const names = wallets.map((w) => w.name).join(', ');
            return { error: `Dompet tidak dikenali. Dompet aktif: ${names}` };
        }

        const restIndex = walletMatch.nextIndex;
        const category = restIndex < tokens.length ? capitalize(tokens[restIndex]) : 'Lainnya';
        const note = restIndex + 1 < tokens.length ? tokens.slice(restIndex + 1).join(' ') : '';
        return {
            type: 'income',
            splits: [{ wallet: walletMatch.wallet, amount }],
            targetWalletId: null,
            category,
            note,
        };
    }

    if (lowerFirst === 'tf') {
        const amount = parseAmount(tokens[1]);
        if (!amount) return null;

        const origin = matchWalletAt(tokens, 2, wallets);
        if (!origin) {
            const names = wallets.map((w) => w.name).join(', ');
            return { error: `Dompet asal tidak dikenali. Dompet aktif: ${names}` };
        }

        const target = matchWalletAt(tokens, origin.nextIndex, wallets);
        if (!target) {
            const names = wallets.map((w) => w.name).join(', ');
            return { error: `Dompet tujuan tidak dikenali. Dompet aktif: ${names}` };
        }

        if (origin.wallet.id === target.wallet.id) {
            return { error: 'Dompet asal dan tujuan harus berbeda.' };
        }

        const note =
            target.nextIndex < tokens.length ? tokens.slice(target.nextIndex).join(' ') : '';
        return {
            type: 'transfer',
            splits: [{ wallet: origin.wallet, amount }],
            targetWalletId: target.wallet.id,
            targetWalletName: target.wallet.name,
            category: 'Transfer',
            note,
        };
    }

    return null;
}

function parseSavingsCommand(text, goals, wsWord) {
    const trimmed = text.trim();
    const tokens = trimmed.split(/\s+/);
    if (tokens.length < 2) return null;

    const lowerFirst = tokens[0].toLowerCase();
    if (lowerFirst !== 'setor' && lowerFirst !== 'tarik') return null;

    const amount = parseAmount(tokens[1]);
    // Abaikan kalimat biasa seperti "setor tugas besok"
    if (!amount) return null;

    if (goals.length === 0) {
        return {
            error: `Belum ada target tabungan di ${wsWord} ini. Silakan buat target terlebih dahulu melalui aplikasi Laci.`,
        };
    }

    const names = formatGoalNames(goals);
    const restMatch = trimmed.match(/^(?:setor|tarik)\s+\S+(?:\s+([\s\S]+))?$/i);
    const rest = (restMatch?.[1] || '').trim();
    if (!rest) {
        return { error: `Nama target belum diisi. Target aktif: ${names}` };
    }

    const pipeIdx = rest.indexOf('|');
    if (pipeIdx !== -1) {
        const targetQuery = rest.slice(0, pipeIdx).trim();
        const note = rest.slice(pipeIdx + 1).trim();
        const { goal, error: matchError } = findGoalByQuery(goals, targetQuery);
        if (matchError) {
            return { error: matchError };
        }
        if (!goal) {
            return { error: `Target "${targetQuery}" tidak ditemukan. Target aktif: ${names}` };
        }
        return {
            type: lowerFirst === 'setor' ? 'deposit' : 'withdraw',
            goal,
            amount,
            note,
        };
    }

    const restTokens = rest.split(/\s+/);
    const goalMatch = matchGoalAt(restTokens, 0, goals);
    if (!goalMatch) {
        return { error: `Target tidak dikenali. Target aktif: ${names}` };
    }
    if (goalMatch.error) {
        return { error: goalMatch.error };
    }

    const note = restTokens.slice(goalMatch.nextIndex).join(' ').trim();
    return {
        type: lowerFirst === 'setor' ? 'deposit' : 'withdraw',
        goal: goalMatch.goal,
        amount,
        note,
    };
}

function computeGoalBalance(goal, entries) {
    let total = Number(goal.initial_amount) || 0;
    for (const entry of entries) {
        if (entry.goal_id !== goal.id) continue;
        const amount = Number(entry.amount) || 0;
        if (entry.type === 'deposit') {
            total += amount;
        } else {
            total -= amount;
        }
    }
    return total;
}

function evaluateSavingsGoal(goal, currentAmount, today = getWibToday()) {
    const targetAmount = Number(goal.target_amount) || 0;
    const cadence = goal.cadence || 'none';
    const plannedAmount =
        goal.planned_amount != null && Number(goal.planned_amount) > 0
            ? Number(goal.planned_amount)
            : null;
    const anchorDay =
        goal.anchor_day != null ? Number(goal.anchor_day) : null;
    const targetDate = parseDateOnly(goal.target_date);

    const isCompleted = currentAmount >= targetAmount;
    const remaining = isCompleted ? 0 : targetAmount - currentAmount;
    const progress =
        targetAmount <= 0
            ? 0
            : Math.min(Math.max(currentAmount / targetAmount, 0), 1);

    let nextDueDate = null;
    if (!isCompleted) {
        if (cadence === 'daily') {
            nextDueDate = today;
        } else if (cadence === 'weekly' && anchorDay != null) {
            nextDueDate = nextWeeklyDate(today, anchorDay);
        } else if (cadence === 'monthly' && anchorDay != null) {
            nextDueDate = nextMonthlyDate(today, anchorDay);
        }
    }

    let suggestedPerPeriod = null;
    let remainingPeriods = null;
    let estimatedCompletionDate = null;
    let daysLeft = null;

    if (!isCompleted) {
        const hasPlan = cadence !== 'none' && plannedAmount != null;
        if (hasPlan) {
            const periods = Math.ceil(remaining / plannedAmount);
            remainingPeriods = periods;
            if (cadence === 'daily') {
                estimatedCompletionDate = addDays(today, periods);
            } else if (cadence === 'weekly') {
                const first = nextDueDate || today;
                estimatedCompletionDate = addDays(first, (periods - 1) * 7);
            } else if (cadence === 'monthly') {
                const first = nextDueDate || today;
                estimatedCompletionDate = addMonthsSafe(
                    first,
                    periods - 1,
                    anchorDay ?? first.day,
                );
            }
        } else if (targetDate != null) {
            estimatedCompletionDate = targetDate;
            daysLeft = Math.round((toUtcMs(targetDate) - toUtcMs(today)) / 86_400_000);
            if (cadence !== 'none') {
                if (daysLeft <= 0) {
                    remainingPeriods = 1;
                    suggestedPerPeriod = remaining;
                } else {
                    let periods = 1;
                    if (cadence === 'daily') {
                        periods = daysLeft;
                    } else if (cadence === 'weekly') {
                        periods = Math.ceil(daysLeft / 7);
                    } else if (cadence === 'monthly') {
                        periods = Math.ceil(daysLeft / 30);
                    }
                    if (periods < 1) periods = 1;
                    remainingPeriods = periods;
                    suggestedPerPeriod = Math.ceil(remaining / periods);
                }
            }
        }
    }

    return {
        targetAmount,
        currentAmount,
        remaining,
        progress,
        percent: Math.round(progress * 100),
        isCompleted,
        cadence,
        plannedAmount,
        anchorDay,
        targetDate,
        daysLeft,
        suggestedPerPeriod,
        remainingPeriods,
        estimatedCompletionDate,
        nextDueDate,
    };
}

async function fetchWorkspaceByGroup(groupJid) {
    const { data, error } = await supabase
        .from('workspaces')
        .select('id, name, category, enabled_modules, is_personal, whatsapp_group_jid')
        .eq('whatsapp_group_jid', groupJid)
        .maybeSingle();

    if (error) throw error;
    return data;
}

async function fetchProfileNames(userIds) {
    const uniqueIds = [...new Set(userIds.filter(Boolean))];
    if (uniqueIds.length === 0) return new Map();

    const { data, error } = await supabase
        .from('profiles')
        .select('id, display_name')
        .in('id', uniqueIds);

    if (error) {
        console.warn('Gagal memuat profiles:', error.message || error);
        return new Map();
    }

    const map = new Map();
    for (const row of data ?? []) {
        map.set(row.id, row.display_name || 'Pengguna');
    }
    return map;
}

async function resolveSenderUser(senderCandidates) {
    if (!senderCandidates.length) return null;

    const { data: rows, error } = await supabase
        .from('user_whatsapp_links')
        .select('user_id, whatsapp_jid')
        .in('whatsapp_jid', senderCandidates)
        .limit(1);

    if (error) throw error;
    const link = rows?.[0];
    if (!link) return null;

    const { data: profile } = await supabase
        .from('profiles')
        .select('display_name')
        .eq('id', link.user_id)
        .maybeSingle();

    return {
        userId: link.user_id,
        whatsappJid: link.whatsapp_jid,
        displayName: profile?.display_name || 'Pengguna',
    };
}

async function fetchMemberRole(workspaceId, userId) {
    const { data, error } = await supabase
        .from('workspace_members')
        .select('role')
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId)
        .maybeSingle();

    if (error) throw error;
    return data?.role || null;
}

async function fetchPaged(queryFactory) {
    const out = [];
    for (let from = 0; ; from += PAGE_SIZE) {
        const { data, error } = await queryFactory().range(from, from + PAGE_SIZE - 1);
        if (error) throw error;
        const rows = data ?? [];
        out.push(...rows);
        if (rows.length < PAGE_SIZE) break;
    }
    return out;
}

async function fetchWallets(workspaceId) {
    return fetchPaged(() =>
        supabase
            .from('wallets')
            .select('id, name, initial_balance')
            .eq('workspace_id', workspaceId)
            .eq('is_active', true)
            .order('created_at', { ascending: true })
            .order('id', { ascending: true }),
    );
}

async function fetchSavingsGoals(workspaceId) {
    return fetchPaged(() =>
        supabase
            .from('savings_goals')
            .select(
                'id, workspace_id, name, target_amount, initial_amount, target_date, ' +
                'cadence, planned_amount, anchor_day, note, created_at',
            )
            .eq('workspace_id', workspaceId)
            .eq('is_active', true)
            .order('created_at', { ascending: true })
            .order('id', { ascending: true }),
    );
}

async function fetchSavingsEntries(workspaceId) {
    return fetchPaged(() =>
        supabase
            .from('savings_entries')
            .select(
                'id, workspace_id, goal_id, type, amount, note, source, created_by, created_at',
            )
            .eq('workspace_id', workspaceId)
            .order('created_at', { ascending: false })
            .order('id', { ascending: false }),
    );
}

async function fetchTransactionsForBalance(workspaceId) {
    return fetchPaged(() =>
        supabase
            .from('transactions')
            .select('id, type, target_wallet_id, transaction_splits(wallet_id, amount)')
            .eq('workspace_id', workspaceId)
            .order('created_at', { ascending: true })
            .order('id', { ascending: true }),
    );
}

async function tryAddActivityLog({
    workspaceId,
    actorId,
    moduleName,
    action,
    entityType,
    entityId,
    summary,
}) {
    try {
        await supabase.from('activity_logs').insert({
            workspace_id: workspaceId,
            actor_id: actorId ?? null,
            module: moduleName,
            action,
            entity_type: entityType,
            entity_id: entityId ?? null,
            summary,
            source: 'whatsapp',
        });
    } catch (err) {
        console.warn('Gagal menulis activity_logs:', err?.message || err);
    }
}

async function saveTransaction(workspaceId, actorUserId, parsed, rawText) {
    const txId = randomUUID();
    const { error: txError } = await supabase.from('transactions').insert({
        id: txId,
        workspace_id: workspaceId,
        type: parsed.type,
        target_wallet_id: parsed.targetWalletId,
        category: parsed.category,
        note: parsed.note,
        source: 'whatsapp',
        raw_text: rawText,
        created_at: new Date().toISOString(),
    });

    if (txError) throw txError;

    const splitRows = parsed.splits.map((s) => ({
        transaction_id: txId,
        wallet_id: s.wallet.id,
        amount: s.amount,
        workspace_id: workspaceId,
    }));

    const { error: splitError } = await supabase
        .from('transaction_splits')
        .insert(splitRows);

    if (splitError) {
        await supabase
            .from('transactions')
            .delete()
            .eq('id', txId)
            .eq('workspace_id', workspaceId);
        throw splitError;
    }

    const total = parsed.splits.reduce((sum, s) => sum + s.amount, 0);
    const typeLabel =
        parsed.type === 'expense'
            ? 'pengeluaran'
            : parsed.type === 'income'
                ? 'pemasukan'
                : 'transfer';
    const desc = parsed.note ? `${parsed.category} (${parsed.note})` : parsed.category;

    await tryAddActivityLog({
        workspaceId,
        actorId: actorUserId,
        moduleName: 'cash_tracker',
        action: 'create',
        entityType: 'transaction',
        entityId: txId,
        summary: `Mencatat ${typeLabel} ${desc} ${formatRupiah(total)}`,
    });

    return { txId, total };
}

async function saveSavingsEntry(workspaceId, actorUserId, parsed) {
    const { data: created, error } = await supabase
        .from('savings_entries')
        .insert({
            workspace_id: workspaceId,
            goal_id: parsed.goal.id,
            type: parsed.type,
            amount: parsed.amount,
            note: parsed.note,
            source: 'whatsapp',
            created_by: actorUserId,
            created_at: new Date().toISOString(),
        })
        .select('id')
        .single();

    if (error) throw error;

    const verb = parsed.type === 'deposit' ? 'Menyetor ke' : 'Menarik dari';
    await tryAddActivityLog({
        workspaceId,
        actorId: actorUserId,
        moduleName: 'savings',
        action: 'create',
        entityType: 'savings_entry',
        entityId: created.id,
        summary: `${verb} ${parsed.goal.name} sebesar ${formatRupiah(parsed.amount)}`,
    });

    return created.id;
}

async function buildBalanceMessage(workspace, walletQuery = '') {
    const [wallets, transactions] = await Promise.all([
        fetchWallets(workspace.id),
        fetchTransactionsForBalance(workspace.id),
    ]);

    if (wallets.length === 0) {
        return `${REPLY_PREFIX} Belum ada dompet aktif di ${spaceWord(workspace)} *${workspace.name}*.`;
    }
    const balances = new Map();
    for (const w of wallets) {
        balances.set(w.id, Number(w.initial_balance) || 0);
    }

    for (const tx of transactions) {
        const splits = tx.transaction_splits ?? [];
        let txTotal = 0;
        for (const s of splits) {
            const amount = Number(s.amount) || 0;
            txTotal += amount;
            const current = balances.get(s.wallet_id) ?? 0;
            if (tx.type === 'income') {
                balances.set(s.wallet_id, current + amount);
            } else {
                balances.set(s.wallet_id, current - amount);
            }
        }
        if (tx.type === 'transfer' && tx.target_wallet_id) {
            const targetCurrent = balances.get(tx.target_wallet_id) ?? 0;
            balances.set(tx.target_wallet_id, targetCurrent + txTotal);
        }
    }

    if (walletQuery) {
        const matched = findByExactName(wallets, walletQuery);
        if (!matched) {
            const names = wallets.map((w) => w.name).join(', ');
            return `${REPLY_PREFIX} Dompet "${walletQuery}" tidak ditemukan.\nDompet aktif: ${names}`;
        }
        const bal = balances.get(matched.id) ?? 0;
        return [
            `${REPLY_PREFIX} Saldo *${matched.name}*`,
            `• Saat ini: ${formatRupiah(bal)}`,
        ].join('\n');
    }

    let grandTotal = 0;
    const lines = wallets.map((w) => {
        const bal = balances.get(w.id) ?? 0;
        grandTotal += bal;
        return `• ${w.name}: ${formatRupiah(bal)}`;
    });

    return `${REPLY_PREFIX} Saldo *${workspace.name}*:\n${lines.join('\n')}\nTotal: ${formatRupiah(grandTotal)}`;
}

async function buildSavingsMessage(workspace, goalQuery = '') {
    const [goals, entries] = await Promise.all([
        fetchSavingsGoals(workspace.id),
        fetchSavingsEntries(workspace.id),
    ]);

    const modTitle = savingsLabel(workspace);
    if (goals.length === 0) {
        return `${REPLY_PREFIX} Belum ada target tabungan di ${spaceWord(workspace)} *${workspace.name}*.`;
    }

    const today = getWibToday();

    if (!goalQuery) {
        let totalCollected = 0;
        let totalTarget = 0;
        let completedCount = 0;

        const lines = goals.map((goal) => {
            const bal = computeGoalBalance(goal, entries);
            const target = Number(goal.target_amount) || 0;
            const pct =
                target <= 0
                    ? 0
                    : Math.round(Math.min(Math.max(bal / target, 0), 1) * 100);
            totalCollected += bal;
            totalTarget += target;
            const done = bal >= target;
            if (done) completedCount++;
            return `• ${goal.name}: ${formatRupiah(bal)} / ${formatRupiah(target)} (${pct}%)${done ? ' ✓' : ''}`;
        });

        const totalPct =
            totalTarget <= 0
                ? 0
                : Math.round(Math.min(Math.max(totalCollected / totalTarget, 0), 1) * 100);

        return [
            `${REPLY_PREFIX} *${modTitle} · ${workspace.name}*`,
            ...lines,
            '',
            `Total terkumpul: ${formatRupiah(totalCollected)}`,
            `Total target: ${formatRupiah(totalTarget)} (${totalPct}%)`,
            `Tercapai: ${completedCount}/${goals.length}`,
        ].join('\n');
    }

    const { goal: matchedGoal, error: matchError } = findGoalByQuery(goals, goalQuery);
    if (matchError) {
        return `${REPLY_PREFIX} ${matchError}`;
    }
    if (!matchedGoal) {
        return `${REPLY_PREFIX} Target "${goalQuery}" tidak ditemukan.\nTarget aktif: ${formatGoalNames(goals)}`;
    }

    const goalEntries = entries.filter((e) => e.goal_id === matchedGoal.id);
    const balance = computeGoalBalance(matchedGoal, goalEntries);
    const ev = evaluateSavingsGoal(matchedGoal, balance, today);

    const lines = [
        `${REPLY_PREFIX} *${matchedGoal.name}*`,
        `• Terkumpul: ${formatRupiah(ev.currentAmount)} / ${formatRupiah(ev.targetAmount)} (${ev.percent}%)`,
    ];

    if (ev.isCompleted) {
        lines.push('• Status: Tercapai!');
    } else {
        lines.push(`• Sisa: ${formatRupiah(ev.remaining)}`);

        let polaText = cadenceLabel(ev.cadence);
        if (ev.cadence === 'weekly' && ev.anchorDay != null) {
            polaText += ` tiap ${weekdayName(ev.anchorDay)}`;
        } else if (ev.cadence === 'monthly' && ev.anchorDay != null) {
            polaText += ` tiap tanggal ${ev.anchorDay}`;
        }
        lines.push(`• Pola: ${polaText}`);

        const unit = cadenceUnit(ev.cadence);
        if (ev.plannedAmount != null && ev.cadence !== 'none') {
            lines.push(`• Rencana setor: ${formatRupiah(ev.plannedAmount)}/${unit}`);
            if (ev.nextDueDate && ev.cadence !== 'daily') {
                lines.push(`• Setor berikutnya: ${formatShortDate(ev.nextDueDate)}`);
            }
            if (ev.estimatedCompletionDate) {
                lines.push(
                    `• Perkiraan selesai: ${formatShortDate(ev.estimatedCompletionDate)} (${ev.remainingPeriods} ${unit} tersisa)`,
                );
            }
        } else if (ev.targetDate != null) {
            let targetSuffix = '';
            if (ev.daysLeft != null && ev.daysLeft < 0) targetSuffix = ' (sudah lewat)';
            else if (ev.daysLeft === 0) targetSuffix = ' (hari ini)';
            lines.push(`• Target tanggal: ${formatShortDate(ev.targetDate)}${targetSuffix}`);

            if (ev.cadence !== 'none') {
                if (ev.nextDueDate && ev.cadence !== 'daily') {
                    lines.push(`• Setor berikutnya: ${formatShortDate(ev.nextDueDate)}`);
                }
                if (ev.suggestedPerPeriod != null) {
                    if (ev.daysLeft != null && ev.daysLeft <= 0) {
                        lines.push(`• Saran setor: ${formatRupiah(ev.suggestedPerPeriod)}`);
                    } else {
                        lines.push(
                            `• Saran setor: ~${formatRupiah(ev.suggestedPerPeriod)}/${unit} (${ev.remainingPeriods} ${unit} tersisa)`,
                        );
                    }
                }
            }
        }
    }

    if (matchedGoal.note && matchedGoal.note.trim()) {
        lines.push(`• Catatan: ${matchedGoal.note.trim()}`);
    }

    if (!workspace.is_personal && goalEntries.length > 0) {
        const actorIds = goalEntries.map((e) => e.created_by).filter(Boolean);
        const nameMap = await fetchProfileNames(actorIds);
        const buckets = new Map();

        for (const entry of goalEntries) {
            const key = entry.created_by || 'system';
            if (!buckets.has(key)) {
                buckets.set(key, {
                    displayName: entry.created_by
                        ? nameMap.get(entry.created_by) || 'Pengguna'
                        : 'Sistem',
                    totalDeposit: 0,
                    totalWithdraw: 0,
                });
            }
            const bucket = buckets.get(key);
            const amount = Number(entry.amount) || 0;
            if (entry.type === 'deposit') bucket.totalDeposit += amount;
            else bucket.totalWithdraw += amount;
        }

        const contributions = [...buckets.values()]
            .map((b) => ({
                ...b,
                netAmount: b.totalDeposit - b.totalWithdraw,
            }))
            .sort((a, b) => {
                if (b.netAmount !== a.netAmount) return b.netAmount - a.netAmount;
                return b.totalDeposit - a.totalDeposit;
            });

        lines.push('');
        lines.push('Kontribusi:');
        for (const c of contributions) {
            const detail =
                c.totalWithdraw > 0
                    ? ` (setor ${formatRupiah(c.totalDeposit)}, tarik ${formatRupiah(c.totalWithdraw)})`
                    : '';
            lines.push(`• ${c.displayName}: ${formatRupiah(c.netAmount)}${detail}`);
        }
    }

    return lines.join('\n');
}

async function buildGroupHelpMessage(workspace) {
    const enabledModules = getEnabledModules(workspace);
    const hasCash = enabledModules.includes('cash_tracker');
    const hasSavings = enabledModules.includes('savings');
    const spaceLabel = workspace.is_personal ? '' : 'Ruang ';

    let walletLine = 'Mengikuti daftar dompet di aplikasi';
    let goalLine = 'Mengikuti daftar target di aplikasi';

    const tasks = [];
    if (hasCash) {
        tasks.push(
            fetchWallets(workspace.id)
                .then((wallets) => {
                    walletLine =
                        wallets.length > 0
                            ? wallets.map((w) => w.name).join(', ')
                            : 'Belum ada dompet (tambah di aplikasi)';
                })
                .catch(() => { }),
        );
    }
    if (hasSavings) {
        tasks.push(
            fetchSavingsGoals(workspace.id)
                .then((goals) => {
                    goalLine =
                        goals.length > 0
                            ? formatGoalNames(goals)
                            : 'Belum ada target (tambah di aplikasi)';
                })
                .catch(() => { }),
        );
    }
    await Promise.all(tasks);

    const lines = [`${REPLY_PREFIX} *Panduan ${spaceLabel}${workspace.name}*`];

    if (hasCash) {
        lines.push(
            '',
            '*Cash Tracker*',
            '• Keluar:',
            '  -10k [nama dompet] [kategori] [catatan]',
            '• Keluar split:',
            '  -10k [dompet 1] [nominal 1] [dompet 2] [nominal 2] [kategori] [catatan]',
            '• Masuk:',
            '  +50k [nama dompet] [kategori] [catatan]',
            '• Transfer:',
            '  tf 50k [dompet asal] [dompet tujuan] [catatan]',
            '• Periksa saldo:',
            '  saldo  |  saldo [nama dompet]',
        );
    }

    if (hasSavings) {
        lines.push(
            '',
            `*${savingsLabel(workspace)}*`,
            '• Setor:',
            '  setor 20k [nama tabungan] [catatan]',
            '• Tarik:',
            '  tarik 20k [nama tabungan] [catatan]',
            '• Periksa tabungan:',
            '  tabungan  |  tabungan [nama tabungan]',
        );
    }

    lines.push(
        '',
        '*Umum*',
        '• status  |  cekid',
        '• verif [kode]  |  sambung [kode]',
    );

    if (hasCash || hasSavings) {
        lines.push('', '*Ketentuan Singkat*');
        lines.push('• Nominal: 10k, 10rb, 10ribu, 1.5jt, 10000, 10.000');
        if (hasCash) {
            lines.push(
                '• Tanpa spasi setelah tanda - atau +',
                '• Kategori hanya 1 kata; seluruh kata selanjutnya adalah catatan (opsional)',
                '• Split: total pecahan wajib sama & tiap dompet 1 kali',
            );
        }
        if (hasSavings) {
            lines.push(
                '• Singkatan target (≥2 kata): huruf depan tiap kata, contoh "HP Gaming" → HG',
                '• Seluruh kata setelah nama tabungan adalah catatan (opsional; dapat menggunakan "|")',
            );
        }
        if (hasCash) {
            lines.push(`• Dompet aktif: ${walletLine}`);
        }
        if (hasSavings) {
            lines.push(`• Target aktif: ${goalLine}`);
        }
    } else {
        lines.push(
            '',
            'Belum ada modul WhatsApp aktif. Silakan aktifkan Cash Tracker atau Tabungan di aplikasi Laci.',
        );
    }

    return lines.join('\n');
}

function buildDmHelpMessage() {
    return [
        `${REPLY_PREFIX} *Panduan Bot Laci*`,
        '',
        '1. Tautkan akun WhatsApp Anda:',
        '   verif [kode]',
        '   (ambil kode di aplikasi Laci → menu Akun & WhatsApp Pribadi)',
        '',
        '2. Tautkan grup ruang atau laci:',
        '   Tambahkan bot ke grup WhatsApp, lalu kirim:',
        '   sambung [kode]',
        '   (ambil kode di menu Pengaturan Laci / Kelola Ruang, khusus Pemilik)',
        '',
        '3. Setelah grup terhubung, ketik "help" di grup untuk melihat format sesuai fitur aktif.',
    ].join('\n');
}

async function handleVerifyCommand(jid, senderCandidates, rawCode, sendReply) {
    const primaryJid = senderCandidates[0];
    if (!primaryJid) {
        await sendReply(jid, `${REPLY_PREFIX} Gagal mengenali identitas WhatsApp pengirim.`);
        return;
    }

    const code = rawCode.trim().toUpperCase();
    const { data: linkRow, error: linkErr } = await supabase
        .from('user_whatsapp_links')
        .select('user_id, whatsapp_jid, link_code')
        .eq('link_code', code)
        .maybeSingle();

    if (linkErr) throw linkErr;
    if (!linkRow) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Kode verifikasi tidak valid atau sudah terpakai. Silakan buat kode baru di aplikasi Laci → Akun & WhatsApp Pribadi.`,
        );
        return;
    }

    const { data: existingOwners, error: existingErr } = await supabase
        .from('user_whatsapp_links')
        .select('user_id, whatsapp_jid')
        .in('whatsapp_jid', senderCandidates);

    if (existingErr) throw existingErr;
    const conflict = (existingOwners ?? []).find(
        (row) => row.user_id !== linkRow.user_id,
    );
    if (conflict) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Akun WhatsApp ini sudah terhubung ke akun Laci lain.`,
        );
        return;
    }

    const { error: updateErr } = await supabase
        .from('user_whatsapp_links')
        .update({
            whatsapp_jid: primaryJid,
            link_code: null,
        })
        .eq('user_id', linkRow.user_id);

    if (updateErr) throw updateErr;

    const { data: profile } = await supabase
        .from('profiles')
        .select('display_name')
        .eq('id', linkRow.user_id)
        .maybeSingle();

    const displayName = profile?.display_name || 'Pengguna';
    await sendReply(
        jid,
        `${REPLY_PREFIX} Berhasil! WhatsApp ini terhubung ke akun *${displayName}*.`,
    );
}

async function handleLinkGroupCommand(jid, isGroup, senderCandidates, rawCode, sendReply) {
    if (!isGroup) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Perintah "sambung" harus dikirim di dalam grup WhatsApp tersebut.`,
        );
        return;
    }

    const sender = await resolveSenderUser(senderCandidates);
    if (!sender) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Silakan verifikasi akun WhatsApp Anda terlebih dahulu. Ambil kode di aplikasi Laci → Akun & WhatsApp Pribadi, lalu kirim:\nverif [kode]`,
        );
        return;
    }

    const code = rawCode.trim().toUpperCase();
    const { data: codeRow, error: codeErr } = await supabase
        .from('workspace_group_codes')
        .select('workspace_id, link_code')
        .eq('link_code', code)
        .maybeSingle();

    if (codeErr) throw codeErr;
    if (!codeRow) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Kode tautan grup tidak valid atau sudah terpakai. Silakan buat kode baru di aplikasi Laci → Pengaturan Laci / Kelola Ruang.`,
        );
        return;
    }

    const role = await fetchMemberRole(codeRow.workspace_id, sender.userId);
    if (role !== 'owner') {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Hanya Pemilik yang dapat menautkan grup WhatsApp.`,
        );
        return;
    }

    const { data: existingWs, error: existingWsErr } = await supabase
        .from('workspaces')
        .select('id, name')
        .eq('whatsapp_group_jid', jid)
        .maybeSingle();

    if (existingWsErr) throw existingWsErr;
    if (existingWs && existingWs.id !== codeRow.workspace_id) {
        await sendReply(
            jid,
            `${REPLY_PREFIX} Grup ini sudah terhubung ke *${existingWs.name}*. Lepas tautan terlebih dahulu melalui aplikasi Laci jika ingin memindahkannya.`,
        );
        return;
    }

    const { data: updatedWs, error: updateWsErr } = await supabase
        .from('workspaces')
        .update({ whatsapp_group_jid: jid })
        .eq('id', codeRow.workspace_id)
        .select('id, name, is_personal')
        .single();

    if (updateWsErr) throw updateWsErr;

    const { error: clearErr } = await supabase
        .from('workspace_group_codes')
        .update({ link_code: null })
        .eq('workspace_id', codeRow.workspace_id);

    if (clearErr) {
        if (clearErr.code === '23502') {
            const { error: delErr } = await supabase
                .from('workspace_group_codes')
                .delete()
                .eq('workspace_id', codeRow.workspace_id);
            if (delErr) throw delErr;
        } else {
            throw clearErr;
        }
    }

    await tryAddActivityLog({
        workspaceId: updatedWs.id,
        actorId: sender.userId,
        moduleName: 'workspace',
        action: 'update',
        entityType: 'whatsapp_group',
        entityId: updatedWs.id,
        summary: 'Menautkan grup WhatsApp',
    });

    await sendReply(
        jid,
        `${REPLY_PREFIX} Grup ini telah terhubung ke *${updatedWs.name}*.\nKetik "help" untuk panduan sesuai fitur aktif.`,
    );
}

function extractText(msg) {
    let content = msg.message;
    if (!content) return '';
    if (content.ephemeralMessage?.message) content = content.ephemeralMessage.message;
    if (content.viewOnceMessage?.message) content = content.viewOnceMessage.message;
    if (content.viewOnceMessageV2?.message) content = content.viewOnceMessageV2.message;
    return content.conversation || content.extendedTextMessage?.text || '';
}

async function startBot() {
    const { state, saveCreds } = await useMultiFileAuthState('auth_info');

    let version;
    try {
        const latest = await fetchLatestBaileysVersion();
        version = latest.version;
    } catch {
        version = undefined;
    }

    const sock = makeWASocket({
        version,
        auth: state,
        logger: pino({ level: 'silent' }),
    });

    sock.ev.on('creds.update', saveCreds);

    async function sendReply(jid, text) {
        const sent = await sock.sendMessage(jid, { text });
        if (sent?.key?.id) {
            rememberId(botSentIds, sent.key.id);
        }
    }

    sock.ev.on('connection.update', (update) => {
        const { connection, lastDisconnect, qr } = update;

        if (qr) {
            console.log('\nScan kode QR berikut dari WhatsApp → Perangkat tertaut:\n');
            qrcode.generate(qr, { small: true });
        }

        if (connection === 'close') {
            const statusCode = lastDisconnect?.error?.output?.statusCode;
            if (statusCode === DisconnectReason.loggedOut) {
                console.log('Sesi WhatsApp keluar. Hapus folder auth_info lalu jalankan ulang.');
            } else {
                console.log('Koneksi terputus, mencoba menyambung ulang dalam 3 detik...');
                setTimeout(startBot, 3000);
            }
        } else if (connection === 'open') {
            console.log('\nBot WhatsApp Laci terhubung (mode multi-grup).');
            console.log('Perintah awal: "verif [kode]" (akun pribadi) dan "sambung [kode]" (di grup ruang/laci).');
        }
    });

    sock.ev.on('messages.upsert', async ({ messages, type }) => {
        if (type !== 'notify' && type !== 'append') return;

        for (const msg of messages) {
            const jid = msg.key?.remoteJid;
            const msgId = msg.key?.id;
            if (!jid || !msgId) continue;

            if (botSentIds.has(msgId)) {
                botSentIds.delete(msgId);
                continue;
            }
            if (processedIds.has(msgId)) continue;

            const msgSec = Number(msg.messageTimestamp || 0);
            if (msgSec > 0 && msgSec < botStartSec) continue;

            const text = extractText(msg).trim();
            if (!text || text.startsWith(REPLY_PREFIX)) continue;

            rememberId(processedIds, msgId);

            const isGroup = jid.endsWith('@g.us');
            const senderCandidates = getSenderCandidates(msg, sock);

            try {
                if (/^cekid$/i.test(text)) {
                    const senderInfo = senderCandidates[0] || '-';
                    console.log(`JID chat: ${jid} | pengirim: ${senderInfo}`);
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} Info ID\nChat: ${jid}\nPengirim: ${senderInfo}`,
                    );
                    continue;
                }

                const verifyMatch = text.match(/^verif\s+([a-z0-9-]+)$/i);
                if (verifyMatch) {
                    await handleVerifyCommand(jid, senderCandidates, verifyMatch[1], sendReply);
                    continue;
                }

                const linkMatch = text.match(/^sambung\s+([a-z0-9-]+)$/i);
                if (linkMatch) {
                    await handleLinkGroupCommand(
                        jid,
                        isGroup,
                        senderCandidates,
                        linkMatch[1],
                        sendReply,
                    );
                    continue;
                }

                const isHelp = /^(help|bantuan)$/i.test(text);
                const isStatus = /^status$/i.test(text);
                const saldoMatch = text.match(/^saldo(?:\s+([\s\S]+))?$/i);
                const isCashTxCandidate = /^[-+](?:rp)?\d/i.test(text) || /^tf\s+/i.test(text);
                const savingsInfoMatch = text.match(/^(?:tabungan|nabung)(?:\s+([\s\S]+))?$/i);
                const isSavingsTxCandidate = /^(?:setor|tarik)\s+/i.test(text);

                if (
                    !isHelp &&
                    !isStatus &&
                    !saldoMatch &&
                    !isCashTxCandidate &&
                    !savingsInfoMatch &&
                    !isSavingsTxCandidate
                ) {
                    continue;
                }

                if (!isGroup) {
                    if (isHelp) {
                        await sendReply(jid, buildDmHelpMessage());
                    }
                    continue;
                }

                const workspace = await fetchWorkspaceByGroup(jid);
                if (!workspace) continue;

                const sender = await resolveSenderUser(senderCandidates);
                if (!sender) {
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} Akun WhatsApp Anda belum terhubung ke Laci.\nBuka aplikasi Laci → Akun & WhatsApp Pribadi, salin kodenya, lalu kirim:\nverif [kode]`,
                    );
                    continue;
                }

                const role = await fetchMemberRole(workspace.id, sender.userId);
                const wsWord = spaceWord(workspace);
                if (!role) {
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} Akun *${sender.displayName}* belum terdaftar di ${wsWord} *${workspace.name}*. Silakan bergabung terlebih dahulu menggunakan kode undangan di aplikasi Laci.`,
                    );
                    continue;
                }

                if (isHelp) {
                    const reply = await buildGroupHelpMessage(workspace);
                    await sendReply(jid, reply);
                    continue;
                }

                const enabledModules = getEnabledModules(workspace);
                if (isStatus) {
                    const moduleNames = enabledModules
                        .map((m) => moduleDisplayName(m, workspace.is_personal))
                        .join(', ');
                    const statusTitle = workspace.is_personal ? 'Status Laci' : 'Status Grup';
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} ${statusTitle}\nNama: ${workspace.name}\nAkun: ${sender.displayName} (${roleLabel(role)})\nModul aktif: ${moduleNames}`,
                    );
                    continue;
                }

                // --- MODUL TABUNGAN ---
                if (savingsInfoMatch || isSavingsTxCandidate) {
                    const modLabel = savingsLabel(workspace);
                    if (!enabledModules.includes('savings')) {
                        await sendReply(
                            jid,
                            `${REPLY_PREFIX} Fitur ${modLabel} belum aktif di ${wsWord} *${workspace.name}*. Silakan aktifkan melalui pengaturan di aplikasi Laci.`,
                        );
                        continue;
                    }

                    if (savingsInfoMatch) {
                        const goalQuery = (savingsInfoMatch[1] || '').trim();
                        const reply = await buildSavingsMessage(workspace, goalQuery);
                        await sendReply(jid, reply);
                        continue;
                    }

                    // Hanya cek nominal dulu biar chat biasa seperti "setor berkas" tidak dibalas error
                    const maybeTokens = text.split(/\s+/);
                    if (!parseAmount(maybeTokens[1])) continue;

                    if (role !== 'owner' && role !== 'member') {
                        await sendReply(
                            jid,
                            `${REPLY_PREFIX} Peran Anda (*${sender.displayName}*) di ${wsWord} *${workspace.name}* adalah Penonton, sehingga hanya dapat melihat tabungan dan status.`,
                        );
                        continue;
                    }

                    const [goals, entries] = await Promise.all([
                        fetchSavingsGoals(workspace.id),
                        fetchSavingsEntries(workspace.id),
                    ]);
                    const parsedSavings = parseSavingsCommand(text, goals, wsWord);
                    if (!parsedSavings) continue;

                    if (parsedSavings.error) {
                        await sendReply(jid, `${REPLY_PREFIX} ${parsedSavings.error}`);
                        continue;
                    }

                    const currentBalance = computeGoalBalance(parsedSavings.goal, entries);
                    if (parsedSavings.type === 'withdraw' && parsedSavings.amount > currentBalance) {
                        await sendReply(
                            jid,
                            `${REPLY_PREFIX} Saldo *${parsedSavings.goal.name}* saat ini ${formatRupiah(currentBalance)}, tidak mencukupi untuk penarikan sebesar ${formatRupiah(parsedSavings.amount)}.`,
                        );
                        continue;
                    }

                    await saveSavingsEntry(workspace.id, sender.userId, parsedSavings);

                    const nextBalance =
                        parsedSavings.type === 'deposit'
                            ? currentBalance + parsedSavings.amount
                            : currentBalance - parsedSavings.amount;
                    const targetAmount = Number(parsedSavings.goal.target_amount) || 0;
                    const nextPct =
                        targetAmount <= 0
                            ? 0
                            : Math.round(Math.min(Math.max(nextBalance / targetAmount, 0), 1) * 100);
                    const actionLabel = parsedSavings.type === 'deposit' ? 'Setor' : 'Tarik';
                    const prep = parsedSavings.type === 'deposit' ? 'ke' : 'dari';

                    const replyLines = [
                        `${REPLY_PREFIX} Tersimpan di *${workspace.name}*`,
                        `${actionLabel} ${formatRupiah(parsedSavings.amount)} ${prep} *${parsedSavings.goal.name}*`,
                        `Terkumpul: ${formatRupiah(nextBalance)} / ${formatRupiah(targetAmount)} (${nextPct}%)`,
                    ];
                    if (parsedSavings.note) {
                        replyLines.push(`Catatan: ${parsedSavings.note}`);
                    }
                    if (!workspace.is_personal) {
                        replyLines.push(`Oleh: ${sender.displayName}`);
                    }

                    await sendReply(jid, replyLines.join('\n'));
                    continue;
                }

                // --- MODUL CASH TRACKER ---
                if (!enabledModules.includes('cash_tracker')) {
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} Fitur Cash Tracker belum aktif di ${wsWord} *${workspace.name}*. Silakan aktifkan melalui pengaturan di aplikasi Laci.`,
                    );
                    continue;
                }

                if (saldoMatch) {
                    const walletQuery = (saldoMatch[1] || '').trim();
                    const reply = await buildBalanceMessage(workspace, walletQuery);
                    await sendReply(jid, reply);
                    continue;
                }

                if (role !== 'owner' && role !== 'member') {
                    await sendReply(
                        jid,
                        `${REPLY_PREFIX} Peran Anda (*${sender.displayName}*) di ${wsWord} *${workspace.name}* adalah Penonton, sehingga hanya dapat melihat saldo dan status.`,
                    );
                    continue;
                }

                const wallets = await fetchWallets(workspace.id);
                const parsed = parseCashCommand(text, wallets, wsWord);
                if (!parsed) continue;

                if (parsed.error) {
                    await sendReply(jid, `${REPLY_PREFIX} ${parsed.error}`);
                    continue;
                }

                const { total } = await saveTransaction(
                    workspace.id,
                    sender.userId,
                    parsed,
                    text,
                );

                const detail =
                    parsed.type === 'transfer'
                        ? `${parsed.splits[0].wallet.name} → ${parsed.targetWalletName}`
                        : parsed.splits
                            .map((s) => `${s.wallet.name} ${formatRupiah(s.amount)}`)
                            .join(' + ');
                const noteText = parsed.note ? ` · ${parsed.note}` : '';
                const label =
                    parsed.type === 'expense'
                        ? 'Pengeluaran'
                        : parsed.type === 'income'
                            ? 'Pemasukan'
                            : 'Transfer';

                await sendReply(
                    jid,
                    `${REPLY_PREFIX} Tersimpan di *${workspace.name}*\n${label} ${formatRupiah(total)}\n${detail} · ${parsed.category}${noteText}\nOleh: ${sender.displayName}`,
                );
            } catch (err) {
                console.error('Gagal memproses pesan:', err);
                await sendReply(
                    jid,
                    `${REPLY_PREFIX} Terjadi kendala saat memproses permintaan Anda. Silakan coba beberapa saat lagi.`,
                );
            }
        }
    });
}

startBot();