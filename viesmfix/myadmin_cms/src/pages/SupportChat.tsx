import React, { useEffect, useRef, useState } from 'react'
import { MessageCircle, Send, User, HeadphonesIcon } from 'lucide-react'

interface Message { role: 'agent' | 'user'; text: string; ts: string }

const WS_URL = (import.meta.env.VITE_API_BASE_URL || 'http://localhost:8000/api/v1')
  .replace(/^http/, 'ws')

export default function SupportChat() {
  const [msgs, setMsgs]       = useState<Message[]>([
    { role: 'agent', text: 'Hello! This is the ViesMFix support console. How can I help this user today?', ts: new Date().toISOString() }
  ])
  const [input, setInput]     = useState('')
  const [connected, setConnected] = useState(false)
  const wsRef = useRef<WebSocket | null>(null)
  const bottomRef = useRef<HTMLDivElement>(null)

  useEffect(() => {
    const ws = new WebSocket(`${WS_URL}/ws/support?token=demo`)
    wsRef.current = ws

    ws.onopen  = () => setConnected(true)
    ws.onclose = () => setConnected(false)
    ws.onerror = () => setConnected(false)

    ws.onmessage = (ev) => {
      try {
        const data = JSON.parse(ev.data)
        setMsgs(prev => [...prev, { role: 'user', text: data.message ?? data.text ?? ev.data, ts: new Date().toISOString() }])
      } catch {
        setMsgs(prev => [...prev, { role: 'user', text: ev.data, ts: new Date().toISOString() }])
      }
    }

    return () => ws.close()
  }, [])

  useEffect(() => { bottomRef.current?.scrollIntoView({ behavior: 'smooth' }) }, [msgs])

  const send = () => {
    if (!input.trim()) return
    const msg: Message = { role: 'agent', text: input, ts: new Date().toISOString() }
    setMsgs(prev => [...prev, msg])
    if (wsRef.current?.readyState === WebSocket.OPEN) {
      wsRef.current.send(JSON.stringify({ message: input, role: 'agent' }))
    }
    setInput('')
  }

  return (
    <div className="flex flex-col h-full space-y-4 animate-fade-in" style={{ height: 'calc(100vh - 8rem)' }}>
      <div className="flex items-center justify-between">
        <div>
          <h2 className="text-xl font-bold text-surface-50">Support Chat</h2>
          <p className="text-sm text-surface-400">Real-time WebSocket — user support console</p>
        </div>
        <div className="flex items-center gap-2">
          <span className={`w-2 h-2 rounded-full ${connected ? 'bg-emerald-400 animate-pulse' : 'bg-surface-600'}`} />
          <span className="text-xs text-surface-400">{connected ? 'Connected' : 'Disconnected'}</span>
        </div>
      </div>

      {/* Chat window */}
      <div className="flex-1 glass-card overflow-y-auto p-5 space-y-3 min-h-0">
        {msgs.map((m, i) => (
          <div key={i} className={`flex gap-3 items-start ${m.role === 'agent' ? 'flex-row-reverse' : ''}`}>
            <div className={`w-8 h-8 rounded-full flex items-center justify-center flex-shrink-0 ${m.role === 'agent' ? 'bg-brand-500/20' : 'bg-surface-700/60'}`}>
              {m.role === 'agent'
                ? <HeadphonesIcon size={14} className="text-brand-400" />
                : <User size={14} className="text-surface-400" />}
            </div>
            <div className={`max-w-sm rounded-2xl px-4 py-2.5 text-sm ${m.role === 'agent' ? 'bg-brand-500/20 text-brand-100 rounded-tr-sm' : 'bg-surface-800/60 text-surface-200 rounded-tl-sm'}`}>
              <p>{m.text}</p>
              <p className={`text-xs mt-1 ${m.role === 'agent' ? 'text-brand-400/60' : 'text-surface-500'}`}>
                {new Date(m.ts).toLocaleTimeString()}
              </p>
            </div>
          </div>
        ))}
        <div ref={bottomRef} />
      </div>

      {/* Input bar */}
      <div className="flex gap-3">
        <input
          className="input-field flex-1"
          placeholder="Type your support message…"
          value={input}
          onChange={e => setInput(e.target.value)}
          onKeyDown={e => e.key === 'Enter' && send()}
        />
        <button onClick={send} disabled={!input.trim()} className="btn-primary px-5">
          <Send size={14} />
        </button>
      </div>
    </div>
  )
}
