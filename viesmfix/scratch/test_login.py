import os
import httpx
import jwt

SUPABASE_URL = "https://fruetivdirwjotdnhlny.supabase.co"
# The anon key provided previously
SUPABASE_ANON_KEY = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZydWV0aXZkaXJ3am90ZG5obG55Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM5NzAxODgsImV4cCI6MjA5OTU0NjE4OH0.TMhLEhHqTq5X8Kz1u1G9r-L8C6o2VwY_bX9Uv7kIu3Q"

def login():
    # If the key is truncated, let's just grab it directly from backend/.env manually using python
    anon_key = ""
    with open("backend/.env", "r") as f:
        for line in f:
            if line.startswith("SUPABASE_ANON_KEY="):
                anon_key = line.split("=", 1)[1].strip().strip('"').strip("'")
                break
                
    url = f"{SUPABASE_URL}/auth/v1/token?grant_type=password"
    headers = {
        "apikey": anon_key,
        "Content-Type": "application/json"
    }
    data = {
        "email": "elvisssekyanzi1@gmail.com",
        "password": "Su4at3#0"
    }
    
    response = httpx.post(url, headers=headers, json=data)
    if response.status_code != 200:
        print("Login failed:", response.text)
        return
        
    token = response.json().get("access_token")
    print("Token found!")
    
    try:
        header = jwt.get_unverified_header(token)
        print("Token Header:", header)
    except Exception as e:
        print("Header extraction failed:", str(e))

if __name__ == "__main__":
    login()
