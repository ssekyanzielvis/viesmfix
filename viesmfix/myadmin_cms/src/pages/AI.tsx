import React, { useState } from 'react'
import { Sparkles, BrainCircuit, Type, Languages, Shield, AlignLeft } from 'lucide-react'

export default function AI() {
  const [modules, setModules] = useState([
    { id: 'rec', name: 'Personalized Recommendations', desc: 'Analyzes watch history to suggest content.', icon: BrainCircuit, active: true },
    { id: 'cap', name: 'Auto-Generated Captions', desc: 'Whisper AI pipeline for real-time transcription.', icon: Type, active: true },
    { id: 'sum', name: 'Auto-Generated Summaries', desc: 'Gemini Pro generated plot summaries for UX.', icon: AlignLeft, active: false },
    { id: 'mod', name: 'Content Moderation', desc: 'Auto-flags abusive comments and fake ratings.', icon: Shield, active: true },
    { id: 'trn', name: 'Translation Pipeline', desc: 'Auto-translates metadata into 10+ languages.', icon: Languages, active: false },
  ])

  const toggleModule = (id: string) => {
    setModules(modules.map(m => m.id === id ? { ...m, active: !m.active } : m))
  }

  return (
    <div className="space-y-6 animate-in">
      <div className="flex items-center justify-between border-b border-surface-800 pb-4">
        <h2 className="text-2xl font-bold text-white flex items-center gap-2">
          <Sparkles className="text-brand-400" /> AI Services Configuration
        </h2>
      </div>

      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-6">
        {modules.map((mod) => (
          <div key={mod.id} className="card p-6 flex flex-col h-full border border-surface-800 hover:border-brand-500/30 transition-colors">
            <div className="flex justify-between items-start mb-4">
              <div className="w-12 h-12 rounded-lg bg-surface-800 flex items-center justify-center text-brand-400">
                <mod.icon size={24} />
              </div>
              <button 
                onClick={() => toggleModule(mod.id)}
                className={`w-12 h-6 rounded-full transition-colors relative flex items-center ${mod.active ? 'bg-emerald-500' : 'bg-surface-700'}`}
              >
                <div className={`w-4 h-4 rounded-full bg-white absolute transition-transform ${mod.active ? 'translate-x-7' : 'translate-x-1'}`} />
              </button>
            </div>
            <h3 className="text-xl font-bold text-white mb-2">{mod.name}</h3>
            <p className="text-surface-400 text-sm mb-6 flex-1">{mod.desc}</p>
            
            <div className="border-t border-surface-800 pt-4 flex items-center justify-between text-xs font-medium">
              <span className="text-surface-500">Status</span>
              {mod.active ? (
                <span className="text-emerald-400 flex items-center gap-1.5"><span className="w-1.5 h-1.5 rounded-full bg-emerald-500 animate-pulse" /> Active</span>
              ) : (
                <span className="text-surface-500">Disabled</span>
              )}
            </div>
          </div>
        ))}
      </div>
    </div>
  )
}
