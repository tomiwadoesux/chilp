import React, { useEffect } from 'react';
import { StatusBar } from 'expo-status-bar';
import { useStore } from './src/store';
import { Setup } from './src/ui/Setup';
import { ListScreen } from './src/ui/ListScreen';
import { useFonts } from 'expo-font';
import { View } from 'react-native';
import { colors, fontFiles } from './src/ui/theme';

export default function App() {
  const phase = useStore((s) => s.phase);
  const hydrate = useStore((s) => s.hydrate);
  useEffect(() => { void hydrate(); }, []);
  const [fontsReady, fontError] = useFonts(fontFiles);
  if (!fontsReady && !fontError) return <View style={{ flex: 1, backgroundColor: colors.paper }} />;
  return (
    <>
      <StatusBar style="dark" />
      {phase === 'setup' ? <Setup /> : <ListScreen />}
    </>
  );
}
