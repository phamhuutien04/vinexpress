import { createClient } from "npm:@supabase/supabase-js@2";
const headers = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (data: unknown, status = 200) => Response.json(data, { status, headers });
const locations = new Map<string, { lat: number; lng: number; expires: number }>();
let geocodeQueue: Promise<unknown> = Promise.resolve();
let lastLookup = 0;
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers });
  if (req.method !== "POST") return reply({ error: "Chỉ hỗ trợ POST." }, 405);
  try {
    const authorization = req.headers.get("Authorization");
    if (!authorization) return reply({ error: "Bạn cần đăng nhập." }, 401);
    const client = createClient(Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authorization } } });
    const { data: auth, error: authError } = await client.auth.getUser();
    if (authError || !auth.user) return reply({ error: "Phiên đăng nhập đã hết hạn." }, 401);
    const { orderId } = await req.json();
    if (!Number.isSafeInteger(orderId) || orderId <= 0) return reply({ error: "Mã đơn không hợp lệ." }, 400);
    // RPC authorizes this employee against the parcel and holding warehouse.
    const { data: origin, error } = await client.rpc("kho_xuat_phat_giao_hoan", { p_don_hang_id: orderId });
    if (error) return reply({ error: "Chưa đọc được kho xuất phát. Kiểm tra migration 20261225000008." }, 409);
    if (!origin?.id || !origin?.dia_chi) return reply({ error: "Kiện hoàn không được giao cho bạn tại kho này." }, 403);
    const valid = (lat: number, lng: number) => Number.isFinite(lat) && Number.isFinite(lng) &&
      lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
    if (origin.vi_do != null && origin.kinh_do != null &&
        valid(Number(origin.vi_do), Number(origin.kinh_do))) return reply(origin);
    const address = String(origin.dia_chi);
    const full = [...new Set(address.split(",").map(s => s.trim()).filter(Boolean))].join(", ");
    const key = String(origin.id) + ":" + full;
    const lookup = geocodeQueue.then(async () => {
      const cached = locations.get(key);
      if (cached && cached.expires > Date.now()) return cached;
      // Serialize uncached lookups in this instance; never geocode every GPS tick.
      const delay = 1100 - (Date.now() - lastLookup);
      if (delay > 0) await new Promise(resolve => setTimeout(resolve, delay));
      lastLookup = Date.now();
      const url = new URL("https://nominatim.openstreetmap.org/search");
      url.searchParams.set("q", full + ", Việt Nam");
      url.searchParams.set("format", "jsonv2");
      url.searchParams.set("countrycodes", "vn");
      url.searchParams.set("limit", "1");
      const res = await fetch(url, {
        headers: { "User-Agent": "VinExpress/1.0 (https://vinexpress.click)" },
        signal: AbortSignal.timeout(15000),
      });
      if (!res.ok) throw new Error("geocode unavailable");
      const body = await res.json();
      if (!Array.isArray(body) || body.length === 0) return null;
      const lat = Number(body[0].lat), lng = Number(body[0].lon);
      if (!valid(lat, lng)) return null;
      const result = { lat, lng, expires: Date.now() + 86400000 };
      if (locations.size >= 200) locations.clear();
      locations.set(key, result);
      return result;
    });
    geocodeQueue = lookup.catch(() => {});
    try {
      const point = await lookup;
      if (!point) return reply({ error: "Không tìm thấy vị trí kho theo địa chỉ: " + address +
        ". Hãy kiểm tra số nhà, đường và tỉnh/thành của kho." }, 422);
      return reply({ ...origin, vi_do: point.lat, kinh_do: point.lng, nguon_toa_do: "Nominatim" });
    } catch {
      return reply({ error: "Nominatim chưa phản hồi. Hãy thử lại sau hoặc dùng tọa độ kho đã lưu." }, 503);
    }
  } catch {
    return reply({ error: "Không xử lý được yêu cầu tìm kho." }, 500);
  }
});
