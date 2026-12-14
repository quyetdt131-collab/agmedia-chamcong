// Hàm máy chủ gửi thông báo nhắc chấm công. Gọi bởi pg_cron (xem supabase/2026-12-14_thong_bao_cron.sql).
// Deploy với verify_jwt = false; hàm tự kiểm tra khoá x-cron-key lưu trong bảng push_keys.
// Không cần đặt secret: khoá VAPID được tạo lần đầu và lưu trong push_keys (chỉ service_role đọc được).
import { createClient } from 'npm:@supabase/supabase-js@2';
import { generateVapidKeys, sendPush, type VapidKeys } from './webpush.ts';

const SUBJECT = 'https://quyetdt131-collab.github.io/agmedia-chamcong/';
const MSG: Record<string, { body: string; tag: string }> = {
  in: { body: 'Bạn nhớ chấm công nhé!', tag: 'nhac-check-in' },
  out: { body: 'Nhớ checkout trước khi về nhé!', tag: 'nhac-check-out' },
  test: { body: 'Thông báo đã bật. Bạn sẽ được nhắc chấm công mỗi ngày.', tag: 'thu-thong-bao' },
};
const json = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), { status, headers: { 'Content-Type': 'application/json' } });

function sameKey(a: string, b: string) {
  if (!a || !b || a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
  const { data: rows, error: e1 } = await db.from('push_keys').select('k,v');
  if (e1) return json({ error: e1.message }, 500);
  const kv = Object.fromEntries((rows ?? []).map((r: { k: string; v: string }) => [r.k, r.v]));
  if (!sameKey(req.headers.get('x-cron-key') ?? '', kv.cron_key ?? '')) return json({ error: 'forbidden' }, 403);

  let keys: VapidKeys;
  if (kv.vapid_public && kv.vapid_private) {
    keys = { publicKey: kv.vapid_public, privateJwk: JSON.parse(kv.vapid_private) };
  } else {
    keys = await generateVapidKeys();
    const { error } = await db.from('push_keys').upsert([
      { k: 'vapid_public', v: keys.publicKey },
      { k: 'vapid_private', v: JSON.stringify(keys.privateJwk) },
    ]);
    if (error) return json({ error: error.message }, 500);
  }

  const body = await req.json().catch(() => ({}));
  const loai = String(body?.loai ?? '');
  if (loai === 'init') return json({ ok: true, publicKey: keys.publicKey });
  const msg = MSG[loai];
  if (!msg) return json({ error: 'loai' }, 400);

  const { data: subs, error: e2 } = await db.rpc('push_targets', { p_loai: loai, p_emp: body?.emp_id ?? null });
  if (e2) return json({ error: e2.message }, 500);

  let sent = 0, removed = 0, failed = 0;
  const gone: number[] = [];
  await Promise.all((subs ?? []).map(async (s: { id: number; endpoint: string; p256dh: string; auth: string }) => {
    try {
      const st = await sendPush(s, { title: 'AG Chấm công', body: msg.body, tag: msg.tag, url: './#cham-cong' }, keys, SUBJECT);
      if (st >= 200 && st < 300) sent++;
      else if (st === 404 || st === 410) gone.push(s.id);
      else failed++;
    } catch (_) { failed++; }
  }));
  if (gone.length) {
    await db.from('push_subs').delete().in('id', gone);
    removed = gone.length;
  }
  return json({ ok: true, loai, targets: subs?.length ?? 0, sent, removed, failed });
});
