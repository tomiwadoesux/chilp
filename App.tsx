import React, { useEffect } from 'react';
import { BackHandler, Linking, View } from 'react-native';
import { StatusBar } from 'expo-status-bar';
import { useFonts } from 'expo-font';
import { useStore } from './src/store';
import { colors, fontFiles } from './src/ui/theme';
import { VoiceProvider } from './src/engine/voice';
import { Onboarding } from './src/ui/Onboarding';
import { Home, NoteScreen, FolderScreen, FoldersScreen, RecentScreen, SearchScreen } from './src/ui/screens';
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

  // Test links: xchilp://demo/<screen> loads the sample notes and opens one screen, for screenshots.
  useEffect(() => {
    const go = (url?: string | null) => {
      const m = url?.match(/^xchilp:\/\/demo\/?([a-zA-Z]*)/);
      if (!m) return;
      const st = useStore.getState();
      const open = () => {
        const s = useStore.getState();
        if (!s.notes.some((n) => n.title === 'Evening pages 1')) s.seedDemo();
        const set = useStore.getState().set;
        set({ onboarded: true, newFolderOpen: false, newFolderName: '', editing: false, selected: [] });
        const byTitle = (t: string) => useStore.getState().notes.find((n) => n.title === t)?.id ?? '';
        switch (m[1]) {
          case 'folders': set({ path: [{ name: 'folders' }] }); break;
          case 'folder': set({ folderView: 'grid', path: [{ name: 'folder', folder: 'Lists' }] }); break;
          case 'folderList': set({ folderView: 'list', path: [{ name: 'folder', folder: 'Lists' }] }); break;
          case 'recent': set({ recentView: 'grid', path: [{ name: 'recent' }] }); break;
          case 'recentList': set({ recentView: 'list', path: [{ name: 'recent' }] }); break;
          case 'newFolder': set({ path: [], newFolderName: 'Recipes', newFolderOpen: true }); break;
          case 'foldersEdit': set({ path: [{ name: 'folders' }], editing: true, selected: ['Poems'] }); break;
          case 'noteText': set({ path: [{ name: 'note', id: byTitle('Call notes') }] }); break;
          case 'notePoem': set({ path: [{ name: 'note', id: byTitle('The walk home') }] }); break;
          case 'makeFolder': useStore.getState().addFolder('Garden'); set({ path: [{ name: 'folders' }] }); break;
          case 'edit': set({ path: [], editing: true }); break;
          default: set({ path: [] });
        }
      };
      if (st.hydrated) open(); else { const un = useStore.subscribe((s) => { if (s.hydrated) { un(); open(); } }); }
    };
    void Linking.getInitialURL().then(go);
    const sub = Linking.addEventListener('url', (e) => go(e.url));
    return () => sub.remove();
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
              {top.name === 'folders' && <FoldersScreen />}
              {top.name === 'recent' && <RecentScreen />}
              {top.name === 'search' && <SearchScreen />}
            </Screen>
          )}
        </View>
      )}
    </VoiceProvider>
  );
}
