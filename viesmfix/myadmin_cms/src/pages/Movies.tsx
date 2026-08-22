import React, { useState } from 'react'
import { Plus, UploadCloud, MoreVertical, Edit2, Calendar, Archive, Trash2, CheckCircle } from 'lucide-react'

export default function Movies() {
  const [activeTab, setActiveTab] = useState<'catalog' | 'upload' | 'bulk'>('catalog')

  const movies = [
    { id: 1, title: 'Inception', status: 'Published', date: '2025-10-12', size: '4.2 GB' },
    { id: 2, title: 'Interstellar', status: 'Scheduled', date: '2026-01-01', size: '5.1 GB' },
    { id: 3, title: 'Dunkirk', status: 'Archived', date: '2023-04-15', size: '2.8 GB' },
  ]

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <div className="flex gap-6">
          <button 
            onClick={() => setActiveTab('catalog')}
            className={`text-lg font-medium transition-colors ${activeTab === 'catalog' ? 'text-brand-400 border-b-2 border-brand-400 pb-4 -mb-4' : 'text-surface-400 hover:text-white'}`}
          >
            Catalog
          </button>
          <button 
            onClick={() => setActiveTab('upload')}
            className={`text-lg font-medium transition-colors ${activeTab === 'upload' ? 'text-brand-400 border-b-2 border-brand-400 pb-4 -mb-4' : 'text-surface-400 hover:text-white'}`}
          >
            Upload Single
          </button>
          <button 
            onClick={() => setActiveTab('bulk')}
            className={`text-lg font-medium transition-colors ${activeTab === 'bulk' ? 'text-brand-400 border-b-2 border-brand-400 pb-4 -mb-4' : 'text-surface-400 hover:text-white'}`}
          >
            Bulk Upload
          </button>
        </div>
        
        {activeTab === 'catalog' && (
          <button className="btn-primary flex items-center gap-2" onClick={() => setActiveTab('upload')}>
            <Plus size={16} /> New Movie
          </button>
        )}
      </div>

      {activeTab === 'catalog' && (
        <div className="card">
          <div className="overflow-x-auto">
            <table className="w-full text-left text-sm text-surface-100">
              <thead className="text-xs uppercase bg-surface-900/50 text-surface-400 border-b border-surface-800">
                <tr>
                  <th className="px-6 py-4">Title</th>
                  <th className="px-6 py-4">Status</th>
                  <th className="px-6 py-4">Release Date</th>
                  <th className="px-6 py-4">File Size</th>
                  <th className="px-6 py-4 text-right">Actions</th>
                </tr>
              </thead>
              <tbody>
                {movies.map((movie) => (
                  <tr key={movie.id} className="border-b border-surface-800/50 hover:bg-surface-800/30">
                    <td className="px-6 py-4 font-medium text-white">{movie.title}</td>
                    <td className="px-6 py-4">
                      <span className={`px-2 py-1 rounded-full text-xs ${
                        movie.status === 'Published' ? 'bg-emerald-500/20 text-emerald-400' :
                        movie.status === 'Scheduled' ? 'bg-blue-500/20 text-blue-400' :
                        'bg-surface-700 text-surface-300'
                      }`}>
                        {movie.status}
                      </span>
                    </td>
                    <td className="px-6 py-4 text-surface-300">{movie.date}</td>
                    <td className="px-6 py-4 text-surface-300">{movie.size}</td>
                    <td className="px-6 py-4 text-right">
                      <div className="group relative inline-block text-left">
                        <button className="p-2 hover:bg-surface-700 rounded-lg text-surface-400 hover:text-white transition-colors">
                          <MoreVertical size={16} />
                        </button>
                        {/* Mock Dropdown */}
                        <div className="hidden group-hover:block absolute right-0 mt-2 w-48 rounded-md shadow-lg bg-surface-800 ring-1 ring-black ring-opacity-5 z-10">
                          <div className="py-1" role="menu">
                            <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><Edit2 size={14}/> Edit</button>
                            <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><CheckCircle size={14}/> Publish</button>
                            <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><Calendar size={14}/> Schedule</button>
                            <button className="w-full text-left px-4 py-2 text-sm text-surface-200 hover:bg-surface-700 flex items-center gap-2"><Archive size={14}/> Archive</button>
                            <div className="border-t border-surface-700 my-1"></div>
                            <button className="w-full text-left px-4 py-2 text-sm text-red-400 hover:bg-surface-700 flex items-center gap-2"><Trash2 size={14}/> Delete</button>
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
      )}

      {activeTab === 'upload' && (
        <div className="card p-8 text-center border-2 border-dashed border-surface-700 hover:border-brand-500 transition-colors cursor-pointer">
          <UploadCloud size={48} className="mx-auto text-brand-400 mb-4" />
          <h3 className="text-xl font-medium text-white mb-2">Drag and drop video file</h3>
          <p className="text-surface-400 mb-6">MP4, MKV, or MOV up to 10GB</p>
          <label className="btn-primary cursor-pointer inline-flex items-center">
            Select File
            <input type="file" accept="video/*" className="hidden" />
          </label>
        </div>
      )}

      {activeTab === 'bulk' && (
        <div className="card p-8">
          <h3 className="text-xl font-medium text-white mb-4">Bulk Upload via CSV/JSON</h3>
          <p className="text-surface-400 mb-6">Upload a manifest file containing metadata and S3 URIs to ingest thousands of titles automatically.</p>
          <div className="border-2 border-dashed border-surface-700 hover:border-brand-500 transition-colors cursor-pointer p-8 text-center rounded-xl">
             <UploadCloud size={48} className="mx-auto text-surface-400 mb-4" />
             <label className="btn-secondary cursor-pointer inline-flex items-center">
               Upload Manifest
               <input type="file" accept=".csv,.json" className="hidden" />
             </label>
          </div>
        </div>
      )}

    </div>
  )
}
