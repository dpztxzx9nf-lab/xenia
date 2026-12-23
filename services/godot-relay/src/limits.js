// Same home or phone connection: the whole IPv4 address, or the IPv6 /64.
export function networkOf(ip) {
  if (!ip || !ip.includes(":")) return ip || "";
  const [head, tail] = ip.toLowerCase().split("::");
  const left = head ? head.split(":") : [];
  const right = tail ? tail.split(":") : [];
  const gap = tail === undefined ? 0 : Math.max(0, 8 - left.length - right.length);
  const parts = [...left, ...Array(gap).fill("0"), ...right];
  return parts.slice(0, 4).map((x) => x.replace(/^0+(?=.)/, "")).join(":");
}

export function takeToken(bucket, limit, now) {
  const elapsed = Math.max(0, now - bucket.at) / 1000;
  bucket.tokens = Math.min(limit.burst, bucket.tokens + elapsed * limit.perSec);
  bucket.at = now;
  if (bucket.tokens < 1) return false;
  bucket.tokens -= 1;
  return true;
}
