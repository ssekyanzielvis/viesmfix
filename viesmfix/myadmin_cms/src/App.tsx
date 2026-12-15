import React from 'react'
import { BrowserRouter, Routes, Route, Navigate, Outlet, useLocation } from 'react-router-dom'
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
import AddContent      from '@/pages/AddContent'
import CreateUser      from '@/pages/CreateUser'
import CreateStream    from '@/pages/CreateStream'
import InternetArchiveCMS from '@/pages/InternetArchiveCMS'
import SeriesManagement   from '@/pages/SeriesManagement'
import DiscoveryHub       from '@/pages/DiscoveryHub'
import Monetization       from '@/pages/Monetization'
import { AuthProvider, useAuth } from '@/lib/AuthContext'
import { ThemeProvider } from '@/lib/ThemeContext'
import { NotificationProvider } from '@/lib/NotificationContext'
import { Loader2 } from 'lucide-react'

const PAGE_TITLES: Record<string, string> = {
  '/':               'Dashboard',
  '/catalog':        'Content & Catalog',
  '/series':         'Series & Bulk Episodes',
  '/discovery':      'Unified Discovery & Availability',
  '/content/create': 'Comprehensive Content Workflow',
  '/content/add':    'Add New Content',
  '/content/new':    'Add New Content',
  '/catalog/create': 'Add New Content',
  '/movies':         'Movies',
  '/live':           'Live Programming',
  '/live/create':    'Create Live Broadcast Studio',
  '/live/edit':      'Edit Live Broadcast Studio',
  '/users':          'User Management',
  '/users/create':   'Create New User / Administrator',
  '/users/new':      'Create New User / Administrator',
  '/comments':       'Comments & Community Moderation',
  '/ratings':        'Ratings & Reviews',
  '/notifications':  'Push Notifications',
  '/sports':         'Sports CMS',
  '/admin':          'Admin Control Center',
  '/gamification':   'Gamification & Quizzes',
  '/dna':            'Movie DNA Engine',
  '/ai':             'AI Services',
  '/reports':        'Reports & Analytics',
  '/categories':       'Category Engine',
  '/feedback':         'Feedback & Support Tickets',
  '/internet-archive': 'Internet Archive Streaming Hub',
  '/subscriptions':    'Subscriptions, Billing & Revenue Control Center',
  '/monetization':     'Subscriptions, Billing & Revenue Control Center',
}

function Layout() {
  const { pathname: path } = useLocation()
  const title =
    PAGE_TITLES[path] ??
    (path.startsWith('/content/edit/')
      ? 'Edit Content'
      : path.startsWith('/live/edit/')
        ? 'Edit Live Broadcast Studio'
        : 'Admin CMS')
  const [sidebarOpen, setSidebarOpen] = React.useState(true)

  return (
    <div className="flex h-screen overflow-hidden bg-zinc-50 dark:bg-surface-950 transition-colors duration-200">
      <Sidebar isOpen={sidebarOpen} />
      <div className={`flex-1 flex flex-col overflow-hidden transition-all duration-300 ${sidebarOpen ? 'ml-60' : 'ml-16'}`}>
        <Header title={title} toggleSidebar={() => setSidebarOpen(!sidebarOpen)} />
        <main className="flex-1 overflow-y-auto p-6 bg-zinc-50 dark:bg-surface-950 transition-colors duration-200">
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
      <div className="min-h-screen bg-zinc-50 dark:bg-surface-950 flex items-center justify-center">
        <Loader2 className="w-8 h-8 text-zinc-900 dark:text-white animate-spin" />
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
    <ThemeProvider>
      <NotificationProvider>
        <AuthProvider>
          <BrowserRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }}>
            <Routes>
              <Route path="/login" element={<Login />} />
              <Route element={<ProtectedRoute><Layout /></ProtectedRoute>}>
                <Route path="/"               element={<Dashboard />} />
                <Route path="/catalog"        element={<Catalog />} />
                <Route path="/series"         element={<SeriesManagement />} />
                <Route path="/discovery"      element={<DiscoveryHub />} />
                <Route path="/content/create" element={<AddContent />} />
                <Route path="/content/add"    element={<AddContent />} />
                <Route path="/content/new"    element={<AddContent />} />
                <Route path="/content/edit/:id" element={<AddContent />} />
                <Route path="/catalog/create" element={<AddContent />} />
                <Route path="/movies"         element={<Movies />} />
                <Route path="/live"           element={<Live />} />
                <Route path="/live/create"    element={<CreateStream />} />
                <Route path="/live/edit/:id"  element={<CreateStream />} />
                <Route path="/users"          element={<Users />} />
                <Route path="/users/create"   element={<CreateUser />} />
                <Route path="/users/new"      element={<CreateUser />} />
                <Route path="/comments"       element={<Comments />} />
                <Route path="/sports"         element={<SportsCMS />} />
                <Route path="/ratings"        element={<Ratings />} />
                <Route path="/notifications"  element={<Notifications />} />
                <Route path="/admin"          element={<AdminControlCenter />} />
                <Route path="/gamification"   element={<GamificationCMS />} />
                <Route path="/dna"            element={<MovieDNACenter />} />
                <Route path="/ai"             element={<AI />} />
                <Route path="/reports"        element={<Reports />} />
                <Route path="/categories"       element={<Categories />} />
                <Route path="/feedback"         element={<FeedbackTickets />} />
                <Route path="/internet-archive" element={<InternetArchiveCMS />} />
                <Route path="/subscriptions"    element={<Monetization />} />
                <Route path="/monetization"     element={<Monetization />} />
                <Route path="*"                 element={<Navigate to="/" replace />} />
              </Route>
            </Routes>
          </BrowserRouter>
        </AuthProvider>
      </NotificationProvider>
    </ThemeProvider>
  )
}
