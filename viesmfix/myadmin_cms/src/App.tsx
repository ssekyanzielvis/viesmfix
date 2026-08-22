import React from 'react'
import { BrowserRouter, Routes, Route, Navigate, Outlet } from 'react-router-dom'
import { Sidebar } from '@/components/Sidebar'
import { Header } from '@/components/Header'
import Dashboard       from '@/pages/Dashboard'
import Movies          from '@/pages/Movies'
import Catalog         from '@/pages/Catalog'
import Live            from '@/pages/Live'
import Users           from '@/pages/Users'
import Comments        from '@/pages/Comments'
import Ratings         from '@/pages/Ratings'
import Notifications   from '@/pages/Notifications'
import AI              from '@/pages/AI'
import Reports         from '@/pages/Reports'
import SportsCMS       from '@/pages/SportsCMS'
import AdminControlCenter from '@/pages/AdminControlCenter'
import GamificationCMS from '@/pages/GamificationCMS'
import MovieDNACenter  from '@/pages/MovieDNACenter'
import Login           from '@/pages/Login'
import Categories      from '@/pages/Categories'
import FeedbackTickets from '@/pages/FeedbackTickets'
import { AuthProvider, useAuth } from '@/lib/AuthContext'
import { Loader2 } from 'lucide-react'

const PAGE_TITLES: Record<string, string> = {
  '/':               'Dashboard',
  '/catalog':        'Content & Catalog',
  '/movies':         'Movies',
  '/live':           'Live Programming',
  '/users':          'User Management',
  '/comments':       'Comments Moderation',
  '/ratings':        'Ratings & Reviews',
  '/notifications':  'Push Notifications',
  '/sports':         'Sports CMS',
  '/admin':          'Admin Control Center',
  '/gamification':   'Gamification & Quizzes',
  '/dna':            'Movie DNA Engine',
  '/ai':             'AI Services',
  '/reports':        'Reports & Analytics',
  '/categories':     'Category Engine',
  '/feedback':       'Support Tickets',
}

function Layout() {
  const path = window.location.pathname
  const title = PAGE_TITLES[path] ?? 'Admin CMS'
  const [sidebarOpen, setSidebarOpen] = React.useState(true)

  return (
    <div className="flex h-screen overflow-hidden">
      <Sidebar isOpen={sidebarOpen} />
      <div className={`flex-1 flex flex-col overflow-hidden transition-all duration-300 ${sidebarOpen ? 'ml-60' : 'ml-16'}`}>
        <Header title={title} toggleSidebar={() => setSidebarOpen(!sidebarOpen)} />
        <main className="flex-1 overflow-y-auto p-6">
          <Outlet />
        </main>
      </div>
    </div>
  )
}

function ProtectedRoute({ children }: { children: React.ReactNode }) {
  const { session, loading } = useAuth()
  
  if (loading) {
    return (
      <div className="min-h-screen bg-surface-950 flex items-center justify-center">
        <Loader2 className="w-8 h-8 text-primary-500 animate-spin" />
      </div>
    )
  }
  
  // Also check for mock token to allow bypassing during development
  if (!session && !sessionStorage.getItem('sb_access_token')) {
    return <Navigate to="/login" replace />
  }
  
  return <>{children}</>
}

export default function App() {
  return (
    <AuthProvider>
      <BrowserRouter>
        <Routes>
          <Route path="/login" element={<Login />} />
          <Route element={<ProtectedRoute><Layout /></ProtectedRoute>}>
          <Route path="/"               element={<Dashboard />} />
          <Route path="/catalog"        element={<Catalog />} />
          <Route path="/movies"         element={<Movies />} />
          <Route path="/live"           element={<Live />} />
          <Route path="/users"          element={<Users />} />
          <Route path="/comments"       element={<Comments />} />
          <Route path="/sports"         element={<SportsCMS />} />
          <Route path="/ratings"        element={<Ratings />} />
          <Route path="/notifications"  element={<Notifications />} />
          <Route path="/admin"          element={<AdminControlCenter />} />
          <Route path="/gamification"   element={<GamificationCMS />} />
          <Route path="/dna"            element={<MovieDNACenter />} />
          <Route path="/ai"             element={<AI />} />
          <Route path="/reports"        element={<Reports />} />
          <Route path="/categories"     element={<Categories />} />
          <Route path="/feedback"       element={<FeedbackTickets />} />
          <Route path="*"               element={<Navigate to="/" replace />} />
          </Route>
        </Routes>
      </BrowserRouter>
    </AuthProvider>
  )
}
