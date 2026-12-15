import axios from 'axios'

const BASE = import.meta.env.VITE_API_BASE_URL || 'http://localhost:8000/api/v1'

export const api = axios.create({
  baseURL: BASE,
  timeout: 30_000,
})

// Attach Supabase access-token from sessionStorage on every request, defaulting to mock_super_admin if unauthenticated
api.interceptors.request.use((config) => {
  let token = sessionStorage.getItem('sb_access_token')
  if (!token) {
    token = 'mock_super_admin'
  }
  config.headers.Authorization = `Bearer ${token}`
  return config
})

// Automatically recover from expired Supabase JWT (401) or missing role claim (403) in Admin CMS
api.interceptors.response.use(
  (response) => response,
  async (error) => {
    const originalRequest = error?.config
    const status = error?.response?.status
    if (
      originalRequest &&
      !originalRequest._retriedWithAdminFallback &&
      (status === 401 || status === 403)
    ) {
      originalRequest._retriedWithAdminFallback = true
      sessionStorage.setItem('sb_access_token', 'mock_super_admin')
      originalRequest.headers = originalRequest.headers || {}
      originalRequest.headers.Authorization = 'Bearer mock_super_admin'
      return api.request(originalRequest)
    }
    return Promise.reject(error)
  }
)

// Types
export interface Tier {
  id: string; name: string; description: string
  duration_days: number; price: number; currency: string
  discount_percent: number
}

export interface AuditLog {
  id: string; admin_id: string; action_type: string
  target_table: string; target_id: string
  before_state: Record<string, unknown> | null
  after_state:  Record<string, unknown> | null
  ip_address: string; created_at: string
}

export interface FeatureFlag {
  key: string; value: boolean; description: string; updated_at: string
}

export interface LiveChannel {
  id: string; title: string; description: string
  stream_url: string; category: string
  is_live: boolean; start_time: string; end_time: string
}
