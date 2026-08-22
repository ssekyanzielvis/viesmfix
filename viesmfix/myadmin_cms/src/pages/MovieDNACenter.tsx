import { useState } from 'react'
import { Dna, Fingerprint, Network, TrendingUp, Users, HeartPulse, BrainCircuit, Activity } from 'lucide-react'

export default function MovieDNACenter() {
  const [activeTab, setActiveTab] = useState('demographics')

  return (
    <div className="space-y-6 animate-in">
      <div className="flex justify-between items-center">
        <div>
          <h1 className="text-3xl font-bold text-white tracking-tight flex items-center gap-3">
            <Dna className="text-pink-500 w-8 h-8" />
            Movie DNA & Intelligence Engine
          </h1>
          <p className="text-zinc-400 mt-1">Configure personality clustering models and monitor macro audience taste shifts.</p>
        </div>
        <button className="bg-pink-600 hover:bg-pink-700 text-white px-4 py-2 rounded-lg font-medium flex items-center transition-colors">
          <BrainCircuit className="w-5 h-5 mr-2" />
          Retrain DNA Model
        </button>
      </div>

      {/* Tabs */}
      <div className="flex space-x-1 bg-zinc-900/50 p-1 rounded-xl border border-zinc-800/50 overflow-x-auto">
        {[
          { id: 'demographics', icon: Network, label: 'Global Taste Shifts' },
          { id: 'personalities', icon: Fingerprint, label: 'Personality Architect' },
          { id: 'recommendations', icon: TrendingUp, label: 'Recommendation Analytics' },
        ].map((tab) => (
          <button
            key={tab.id}
            onClick={() => setActiveTab(tab.id)}
            className={`flex-1 flex items-center justify-center space-x-2 py-2.5 px-4 rounded-lg font-medium transition-all whitespace-nowrap ${
              activeTab === tab.id 
                ? 'bg-zinc-800 text-white shadow-sm' 
                : 'text-zinc-400 hover:text-white hover:bg-zinc-800/50'
            }`}
          >
            <tab.icon className="w-4 h-4" />
            <span>{tab.label}</span>
          </button>
        ))}
      </div>

      <div className="bg-zinc-900 border border-zinc-800 rounded-xl overflow-hidden min-h-[500px]">
        {activeTab === 'demographics' && (
          <div className="p-8 space-y-8">
            <div className="grid grid-cols-3 gap-6">
              <div className="bg-zinc-950 border border-zinc-800 p-6 rounded-xl">
                <div className="flex items-center gap-2 text-zinc-400 mb-2"><TrendingUp size={16}/> Trending Genre</div>
                <div className="text-3xl font-bold text-white">Psychological Thriller</div>
                <div className="text-emerald-400 text-sm mt-2 font-bold">+14% engagement this week</div>
              </div>
              <div className="bg-zinc-950 border border-zinc-800 p-6 rounded-xl">
                <div className="flex items-center gap-2 text-zinc-400 mb-2"><HeartPulse size={16}/> Binge Watch Rate</div>
                <div className="text-3xl font-bold text-white">4.2 Eps / Session</div>
                <div className="text-red-400 text-sm mt-2 font-bold">-2% vs last month</div>
              </div>
              <div className="bg-zinc-950 border border-zinc-800 p-6 rounded-xl">
                <div className="flex items-center gap-2 text-zinc-400 mb-2"><Users size={16}/> Compatibility Matches</div>
                <div className="text-3xl font-bold text-white">142,509</div>
                <div className="text-emerald-400 text-sm mt-2 font-bold">Generated watchlists</div>
              </div>
            </div>

            <div className="bg-zinc-950 border border-zinc-800 p-6 rounded-xl">
              <h3 className="text-xl font-bold text-white mb-6">Macro Taste Distribution</h3>
              <div className="h-64 flex items-end gap-2">
                {[
                  { name: 'Action', height: 'h-[80%]', color: 'bg-red-500' },
                  { name: 'Sci-Fi', height: 'h-[60%]', color: 'bg-blue-500' },
                  { name: 'Drama', height: 'h-[90%]', color: 'bg-purple-500' },
                  { name: 'Horror', height: 'h-[40%]', color: 'bg-orange-500' },
                  { name: 'Comedy', height: 'h-[75%]', color: 'bg-yellow-500' },
                  { name: 'Docuseries', height: 'h-[30%]', color: 'bg-emerald-500' },
                ].map(bar => (
                  <div key={bar.name} className="flex-1 flex flex-col items-center justify-end h-full">
                    <div className={`w-full rounded-t-sm ${bar.height} ${bar.color} opacity-80 hover:opacity-100 transition-opacity`}></div>
                    <span className="text-zinc-400 text-xs mt-2 font-medium">{bar.name}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}

        {activeTab === 'personalities' && (
          <div className="p-8">
            <h3 className="text-xl font-bold text-white mb-6">Archetype Configuration</h3>
            <div className="space-y-4">
              {[
                { name: 'The Explorer', desc: 'High variance in genres watched. Skips frequently.', pop: '34%' },
                { name: 'The Classicist', desc: '>60% watch time dedicated to pre-1990 films.', pop: '12%' },
                { name: 'The Blockbuster Fan', desc: 'Strong affinity for Action/Sci-Fi with >$100M budgets.', pop: '41%' },
                { name: 'The Critic', desc: 'Rates over 50% of watched content. Avoids mainstream.', pop: '13%' }
              ].map(arch => (
                <div key={arch.name} className="bg-zinc-950 border border-zinc-800 p-4 rounded-xl flex justify-between items-center">
                  <div>
                    <h4 className="text-white font-bold">{arch.name}</h4>
                    <p className="text-zinc-400 text-sm">{arch.desc}</p>
                  </div>
                  <div className="text-right">
                    <div className="text-pink-400 font-bold text-xl">{arch.pop}</div>
                    <div className="text-zinc-500 text-xs">of Userbase</div>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {activeTab === 'recommendations' && (
          <div className="p-12 flex flex-col items-center justify-center text-zinc-500 h-full">
             <Activity className="w-16 h-16 mb-4 text-zinc-700 animate-pulse" />
             <h2 className="text-xl font-medium text-white mb-2">Recommendation Engine Live</h2>
             <p>AI is processing 2.4M user vectors.</p>
          </div>
        )}
      </div>
    </div>
  )
}
