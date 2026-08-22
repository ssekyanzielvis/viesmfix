import React from 'react'
import { Search, ShieldBan, CheckCircle, Key, MessageCircle, PlayCircle, MoreVertical } from 'lucide-react'

export default function Users() {
  const users = [
    { id: '1', email: 'elvis@viesmfix.com', plan: 'Premium', status: 'Active', joined: '2025-01-15' },
    { id: '2', email: 'john@example.com', plan: 'Free', status: 'Suspended', joined: '2025-06-22' },
    { id: '3', email: 'sarah@example.com', plan: 'Premium', status: 'Active', joined: '2026-03-10' },
  ]

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between">
        <h2 className="text-2xl font-bold text-white">Subscriber Management</h2>
        <div className="relative w-72">
          <Search className="absolute left-3 top-1/2 -translate-y-1/2 text-surface-400" size={18} />
          <input 
            type="text" 
            placeholder="Search email or ID..." 
            className="w-full bg-surface-900 border border-surface-700 rounded-lg py-2 pl-10 pr-4 text-white focus:outline-none focus:border-brand-500"
          />
        </div>
      </div>

      <div className="card">
        <div className="overflow-x-auto">
          <table className="w-full text-left text-sm text-surface-100">
            <thead className="text-xs uppercase bg-surface-900/50 text-surface-400 border-b border-surface-800">
              <tr>
                <th className="px-6 py-4">User</th>
                <th className="px-6 py-4">Plan</th>
                <th className="px-6 py-4">Status</th>
                <th className="px-6 py-4">Joined</th>
                <th className="px-6 py-4 text-right">Actions</th>
              </tr>
            </thead>
            <tbody>
              {users.map((user) => (
                <tr key={user.id} className="border-b border-surface-800/50 hover:bg-surface-800/30">
                  <td className="px-6 py-4">
                    <div className="flex flex-col">
                      <span className="font-medium text-white">{user.email}</span>
                      <span className="text-xs text-surface-500">ID: {user.id}</span>
                    </div>
                  </td>
                  <td className="px-6 py-4">
                    <span className={`px-2 py-1 rounded-full text-xs font-medium ${user.plan === 'Premium' ? 'bg-amber-500/20 text-amber-400' : 'bg-surface-700 text-surface-300'}`}>
                      {user.plan}
                    </span>
                  </td>
                  <td className="px-6 py-4">
                     <span className={`flex items-center gap-1.5 ${user.status === 'Active' ? 'text-emerald-400' : 'text-red-400'}`}>
                        {user.status === 'Active' ? <CheckCircle size={14}/> : <ShieldBan size={14}/>} {user.status}
                     </span>
                  </td>
                  <td className="px-6 py-4 text-surface-300">{user.joined}</td>
                  <td className="px-6 py-4 text-right">
                    <div className="group relative inline-block text-left">
                      <button className="p-2 hover:bg-surface-700 rounded-lg text-surface-400 hover:text-white transition-colors">
                        <MoreVertical size={16} />
                      </button>
                      <div className="hidden group-hover:block absolute right-0 mt-2 w-56 rounded-md shadow-lg bg-surface-800 ring-1 ring-black ring-opacity-5 z-10">
                        <div className="py-1" role="menu">
                          <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><PlayCircle size={14}/> View Watch History</button>
                          <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><MessageCircle size={14}/> Open Chat</button>
                          <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><Key size={14}/> Reset Password</button>
                          <div className="border-t border-surface-700 my-1"></div>
                          {user.status === 'Active' ? (
                            <button className="w-full text-left px-4 py-2 text-sm text-amber-400 hover:bg-surface-700 flex items-center gap-2"><ShieldBan size={14}/> Suspend User</button>
                          ) : (
                            <button className="w-full text-left px-4 py-2 text-sm text-emerald-400 hover:bg-surface-700 flex items-center gap-2"><CheckCircle size={14}/> Activate User</button>
                          )}
                        </div>
                      </div>
                    </div>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  )
}
