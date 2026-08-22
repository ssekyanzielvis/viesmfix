import React, { useEffect, useState } from 'react'
import { Ticket, Search, MoreVertical, RefreshCw, AlertCircle, CheckCircle, Clock } from 'lucide-react'
import { supabase } from '@/lib/supabase'

interface Feedback {
  id: string
  user_id: string | null
  category: string
  subject: string
  message: string
  status: string
  priority: string
  ai_sentiment: string | null
  created_at: string
}

export default function FeedbackTickets() {
  const [tickets, setTickets] = useState<Feedback[]>([])
  const [loading, setLoading] = useState(true)
  const [searchTerm, setSearchTerm] = useState('')

  const fetchTickets = async () => {
    setLoading(true)
    const { data, error } = await supabase
      .from('user_feedback')
      .select('*')
      .order('created_at', { ascending: false })
      
    if (error) {
      console.error('Error fetching feedback:', error)
    } else if (data) {
      setTickets(data as Feedback[])
    }
    setLoading(false)
  }

  useEffect(() => {
    fetchTickets()
  }, [])

  const updateStatus = async (id: string, newStatus: string) => {
    const { error } = await supabase
      .from('user_feedback')
      .update({ status: newStatus })
      .eq('id', id)
      
    if (!error) {
      setTickets(tickets.map(t => t.id === id ? { ...t, status: newStatus } : t))
    }
  }

  const filteredTickets = tickets.filter(t => 
    t.subject.toLowerCase().includes(searchTerm.toLowerCase()) ||
    t.message.toLowerCase().includes(searchTerm.toLowerCase()) ||
    t.category.toLowerCase().includes(searchTerm.toLowerCase())
  )

  const getStatusIcon = (status: string) => {
    switch (status) {
      case 'Open': return <AlertCircle size={14} className="text-amber-400" />
      case 'In Progress': return <Clock size={14} className="text-blue-400" />
      case 'Resolved': return <CheckCircle size={14} className="text-emerald-400" />
      default: return <AlertCircle size={14} className="text-surface-400" />
    }
  }

  const getPriorityColor = (priority: string) => {
    switch (priority) {
      case 'Urgent': return 'text-red-400 bg-red-400/10 border border-red-400/20'
      case 'High': return 'text-orange-400 bg-orange-400/10 border border-orange-400/20'
      case 'Normal': return 'text-blue-400 bg-blue-400/10 border border-blue-400/20'
      case 'Low': return 'text-surface-400 bg-surface-400/10 border border-surface-400/20'
      default: return 'text-surface-400 bg-surface-400/10 border border-surface-400/20'
    }
  }

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <Ticket className="text-brand-400" />
          Support Tickets
        </h2>
        <div className="flex items-center gap-3">
          <button onClick={fetchTickets} className="p-2 bg-surface-800 hover:bg-surface-700 rounded-lg text-surface-300 transition-colors">
            <RefreshCw size={18} className={loading ? "animate-spin" : ""} />
          </button>
          <div className="relative w-72">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-400" size={18} />
            <input 
              type="text" 
              placeholder="Search subject or category..." 
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              className="w-full bg-surface-900 border border-surface-700 rounded-lg py-2 pl-10 pr-4 text-white focus:outline-none focus:border-brand-500"
            />
          </div>
        </div>
      </div>

      <div className="card">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-sm text-surface-100">
            <thead className="text-xs uppercase bg-surface-900/50 text-surface-400 border-b border-surface-800">
              <tr>
                <th className="px-6 py-4">Ticket</th>
                <th className="px-6 py-4">Category</th>
                <th className="px-6 py-4">Status & Priority</th>
                <th className="px-6 py-4">AI Sentiment</th>
                <th className="px-6 py-4">Created</th>
                <th className="px-6 py-4 text-right">Actions</th>
              </tr>
            </thead>
            <tbody>
              {loading ? (
                <tr><td colSpan={5} className="text-center py-8 text-surface-400">Loading tickets...</td></tr>
              ) : filteredTickets.length === 0 ? (
                <tr><td colSpan={5} className="text-center py-8 text-surface-400">No tickets found</td></tr>
              ) : (
                filteredTickets.map((ticket) => (
                  <tr key={ticket.id} className="border-b border-surface-800/50 hover:bg-surface-800/30">
                    <td className="px-6 py-4">
                      <div className="flex flex-col max-w-sm">
                        <span className="font-medium text-white truncate" title={ticket.subject}>{ticket.subject}</span>
                        <span className="text-xs text-surface-500 truncate" title={ticket.message}>{ticket.message}</span>
                        <span className="text-xs text-surface-600 mt-1">User ID: {ticket.user_id || 'Guest'}</span>
                      </div>
                    </td>
                    <td className="px-6 py-4">
                      <span className="px-2 py-1 rounded-full text-xs font-medium bg-surface-700 text-surface-300">
                        {ticket.category}
                      </span>
                    </td>
                    <td className="px-6 py-4">
                      <div className="flex flex-col gap-2">
                        <div className="flex items-center gap-1.5 font-medium">
                          {getStatusIcon(ticket.status)}
                          <span className={
                            ticket.status === 'Open' ? 'text-amber-400' :
                            ticket.status === 'In Progress' ? 'text-blue-400' :
                            'text-emerald-400'
                          }>{ticket.status}</span>
                        </div>
                        <div>
                          <span className={`px-2 py-0.5 rounded text-[10px] font-semibold uppercase tracking-wider ${getPriorityColor(ticket.priority)}`}>
                            {ticket.priority || 'Normal'}
                          </span>
                        </div>
                      </div>
                    </td>
                    <td className="px-6 py-4">
                      {ticket.ai_sentiment ? (
                        <span className="text-xs text-brand-300 italic flex items-center gap-1">
                          ✨ {ticket.ai_sentiment}
                        </span>
                      ) : (
                        <span className="text-xs text-surface-500">-</span>
                      )}
                    </td>
                    <td className="px-6 py-4 text-surface-400">
                      {new Date(ticket.created_at).toLocaleDateString()}
                    </td>
                    <td className="px-6 py-4 text-right">
                      <div className="group relative inline-block text-left">
                        <button className="p-2 hover:bg-surface-700 rounded-lg text-surface-400 hover:text-white transition-colors">
                          <MoreVertical size={16} />
                        </button>
                        <div className="hidden group-hover:block absolute right-0 mt-2 w-48 rounded-md shadow-lg bg-surface-800 ring-1 ring-black ring-opacity-5 z-10">
                          <div className="py-1">
                            <button onClick={() => updateStatus(ticket.id, 'Open')} className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2">Mark Open</button>
                            <button onClick={() => updateStatus(ticket.id, 'In Progress')} className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2">Mark In Progress</button>
                            <button onClick={() => updateStatus(ticket.id, 'Resolved')} className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2">Mark Resolved</button>
                          </div>
                        </div>
                      </div>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  )
}
