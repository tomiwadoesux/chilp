import React, { useEffect } from 'react';
import { StatusBar } from 'expo-status-bar';
import { useStore } from './src/store';
import { Setup } from './src/ui/Setup';
import { ListScreen } from './src/ui/ListScreen';

export default function App() {
  const phase = useStore((s) => s.phase);
  const hydrate = useStore((s) => s.hydrate);
  useEffect(() => { void hydrate(); }, []);
  return (
    <>
      <StatusBar style="dark" />
      {phase === 'setup' ? <Setup /> : <ListScreen />}
    </>
  );
}
