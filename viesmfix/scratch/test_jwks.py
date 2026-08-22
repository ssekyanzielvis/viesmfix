import httpx

url = "https://fruetivdirwjotdnhlny.supabase.co/auth/v1/jwks"
res = httpx.get(url)
print("Auth JWKS Status:", res.status_code)
print(res.text)

url2 = "https://fruetivdirwjotdnhlny.supabase.co/rest/v1/jwks"
res2 = httpx.get(url2)
print("REST JWKS Status:", res2.status_code)
