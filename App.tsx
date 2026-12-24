import React, { useEffect } from 'react';
import { BackHandler, View } from 'react-native';
import { StatusBar } from 'expo-status-bar';
import { useFonts } from 'expo-font';
import { useStore } from './src/store';
import { colors, fontFiles } from './src/ui/theme';
import { VoiceProvider } from './src/engine/voice';
import { Onboarding } from './src/ui/Onboarding';
import { Home, NoteScreen, FolderScreen, RecentScreen, SearchScreen } from './src/ui/screens';
import { Screen, setInsets } from './src/ui/parts';
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context';
import { modelsOnPhone, startDeviceSetup } from './src/engine/setup';

export default function App() {
  return <SafeAreaProvider><Root /></SafeAreaProvider>;
}

function Root() {
  const insets = useSafeAreaInsets();
  setInsets(insets.top, insets.bottom);
  const hydrated = useStore((s) => s.hydrated);
  const onboarded = useStore((s) => s.onboarded);
  const path = useStore((s) => s.path);
  const [fontsReady, fontError] = useFonts(fontFiles);

  useEffect(() => {
    (async () => {
      await useStore.getState().hydrate();
      // If the models are already on the phone, load them; the cloud covers the wait.
      if (useStore.getState().mode === 'device' && (await modelsOnPhone())) void startDeviceSetup();
    })();
  }, []);

  // The Android back button walks back through the app before leaving it.
  useEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      if (useStore.getState().path.length === 0) return false;
      useStore.getState().pop();
      return true;
    });
    return () => sub.remove();
  }, []);

  if (!hydrated || (!fontsReady && !fontError)) return <View style={{ flex: 1, backgroundColor: colors.paper }} />;

  const top = path[path.length - 1];
  return (
    <VoiceProvider>
      <StatusBar style="dark" />
      {!onboarded ? <Onboarding key={`i${insets.top}:${insets.bottom}`} /> : (
        <View key={`i${insets.top}:${insets.bottom}`} style={{ flex: 1, backgroundColor: colors.paper }}>
          <Home />
          {top && (
            <Screen key={path.length + ':' + JSON.stringify(top)}>
              {top.name === 'note' && <NoteScreen id={top.id} />}
              {top.name === 'folder' && <FolderScreen name={top.folder} />}
              {top.name === 'recent' && <RecentScreen />}
              {top.name === 'search' && <SearchScreen />}
            </Screen>
          )}
        </View>
      )}
    </VoiceProvider>
  );
}
