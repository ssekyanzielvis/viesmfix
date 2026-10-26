import React, { createContext, useContext, useEffect, useState } from 'react'
import { Session, User } from '@supabase/supabase-js'
import { supabase } from './supabase'

interface AuthContextType {
  session: Session | null
  user: User | null
  loading: boolean
  signOut: () => Promise<void>
}

const AuthContext = createContext<AuthContextType>({
  session: null,
  user: null,
  loading: true,
  signOut: async () => {},
})

export const useAuth = () => useContext(AuthContext)

export const AuthProvider = ({ children }: { children: React.ReactNode }) => {
  const [session, setSession] = useState<Session | null>(null)
  const [user, setUser] = useState<User | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    // Check if mock token is present
    const mockToken = sessionStorage.getItem('sb_access_token')
    if (mockToken) {
      setLoading(false)
    }

    // Get initial session with a fallback/timeout
    const initAuth = async () => {
      try {
        const { data } = await Promise.race([
          supabase.auth.getSession(),
          new Promise<{ data: { session: null } }>((resolve) => 
            setTimeout(() => resolve({ data: { session: null } }), 1500)
          )
        ])
        if (data?.session) {
          setSession(data.session)
          setUser(data.session.user)
          sessionStorage.setItem('sb_access_token', data.session.access_token)
        }
      } catch (err) {
        console.warn('Supabase auth getSession error:', err)
      } finally {
        setLoading(false)
      }
    }

    initAuth()

    // Listen for auth changes
    const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, session) => {
      setSession(session)
      setUser(session?.user ?? null)
      
      if (session?.access_token) {
        sessionStorage.setItem('sb_access_token', session.access_token)
      } else if (_event === 'SIGNED_OUT') {
        sessionStorage.removeItem('sb_access_token')
      }
      
      setLoading(false)
    })

    return () => subscription.unsubscribe()
  }, [])

  const signOut = async () => {
    await supabase.auth.signOut()
    sessionStorage.removeItem('sb_access_token')
  }

  return (
    <AuthContext.Provider value={{ session, user, loading, signOut }}>
      {children}
    </AuthContext.Provider>
  )
}
