import React, { useEffect, useRef, useState } from 'react';
import { Animated, BackHandler, Linking, StyleSheet, View } from 'react-native';
import { StatusBar } from 'expo-status-bar';
import { useFonts } from 'expo-font';
import { useStore, type Route } from './src/store';
import { colors, fontFiles } from './src/ui/theme';
import { VoiceProvider } from './src/engine/voice';
import { Onboarding } from './src/ui/Onboarding';
import { Flight, Home, NoteScreen, FolderScreen, FoldersScreen, RecentScreen } from './src/ui/screens';
import { SearchScreen } from './src/ui/search';
import { ShelfScreen, ShelvesScreen } from './src/ui/shelves';
import { settingsBack } from './src/ui/settings';
import { OnTop } from './src/ui/compose';
import { calm, comingOf, Page, setInsets, stage } from './src/ui/parts';
import { SafeAreaProvider, useSafeAreaInsets } from 'react-native-safe-area-context';
import { modelsOnPhone, startDeviceSetup } from './src/engine/setup';

export default function App() {
  return <SafeAreaProvider><Root /></SafeAreaProvider>;
}

/** Home, and the pages on top of it. The one just left stays a moment to slide away; the ones covered are not drawn. */
function Pages({ path }: { path: Route[] }) {
  const [st, setSt] = useState<{ path: Route[]; leaving: Route | null; settled: number }>({ path, leaving: null, settled: -1 });
  if (st.path !== path) {
    const back = path.length < st.path.length;
    setSt({ path, leaving: back ? st.path[st.path.length - 1] : null, settled: Math.min(st.settled, path.length - 1) });
  }
  const fresh = useStore((s) => s.freshId);
  const all = st.leaving ? [...path, st.leaving] : path;
  /** How far in each page is. The one under it moves by the same number, so the two always go together. */
  const values = useRef(new Map<string, Animated.Value>()).current;
  const keyOf = (r: Route, i: number) => i + ':' + r.name + ':' + (r.name === 'note' ? r.id : r.name === 'folder' ? r.folder : r.name === 'shelf' ? r.shelf : '');
  const valueOf = (i: number) => { const k = keyOf(all[i], i); if (!values.has(k)) values.set(k, new Animated.Value(0)); return values.get(k)!; };
  const ways = useRef(new Map<string, ReturnType<typeof comingOf>>()).current;
  // How a page came is how it goes, whatever has changed since.
  const wayOf = (i: number) => { const k = keyOf(all[i], i); if (!ways.has(k)) ways.set(k, comingOf(all[i], fresh)); return ways.get(k)!; };
  // Pages that are gone leave nothing behind, however they went.
  useEffect(() => { const now = new Set(all.map(keyOf)); for (const k of [...values.keys()]) if (!now.has(k)) { values.delete(k); ways.delete(k); } });
  /** What the page above does to the one below: a note leaves it a little smaller, any other page pushes it aside. */
  const under = (i: number) => {
    if (i >= all.length || calm) return undefined;
    const v = valueOf(i), grow = wayOf(i) === 'grow';
    return { transform: [{ translateX: v.interpolate({ inputRange: [0, 1], outputRange: [0, grow ? 0 : -112] }) }, { scale: v.interpolate({ inputRange: [0, 1], outputRange: [1, grow ? 0.94 : 1] }) }] };
  };
  return (
    <>
      <Animated.View
        collapsable={false}
        pointerEvents={path.length ? 'none' : 'auto'}
        importantForAccessibility={path.length ? 'no-hide-descendants' : 'auto'}
        style={[StyleSheet.absoluteFill, { opacity: st.settled >= 0 ? 0 : 1 }, under(0)]}
      >
        <OnTop.Provider value={path.length === 0}><Home /></OnTop.Provider>
      </Animated.View>
      {all.map((r, i) => {
        const k = keyOf(r, i), v = valueOf(i);
        return (
          <Animated.View key={k} pointerEvents="box-none" style={[StyleSheet.absoluteFill, under(i + 1)]}>
            <Page
              v={v} way={wayOf(i)} from={'from' in r ? r.from : undefined} leaving={i >= path.length} covered={i < st.settled}
              over={r.name === 'folder' && r.from ? <Flight name={r.folder} from={r.from} v={v} /> : undefined}
              onIn={() => setSt((s) => ({ ...s, settled: Math.min(i, s.path.length - 1) }))}
              onLift={() => setSt((s) => ({ ...s, settled: Math.min(s.settled, i - 1) }))}
              onGone={() => { values.delete(k); ways.delete(k); setSt((s) => ({ ...s, leaving: null })); }}
              onClose={() => useStore.getState().pop()}
            >
              <OnTop.Provider value={i === path.length - 1}>
                {r.name === 'note' && <NoteScreen id={r.id} />}
                {r.name === 'folder' && <FolderScreen name={r.folder} flown={!!r.from} />}
                {r.name === 'folders' && <FoldersScreen />}
                {r.name === 'recent' && <RecentScreen />}
                {r.name === 'shelves' && <ShelvesScreen />}
                {r.name === 'shelf' && <ShelfScreen name={r.shelf} />}
                {r.name === 'search' && <SearchScreen />}
              </OnTop.Provider>
            </Page>
          </Animated.View>
        );
      })}
    </>
  );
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
        // Film links use the small demo set the older walks were written against; "months" uses the seven months.
        if (m[1] === 'months') { if (!s.notes.some((n) => n.id.startsWith('ex-'))) { s.set({ notes: [], folders: ['Inbox'], shelves: [], bands: {}, made: {} }); s.fillMonths(); } }
        else if (!s.notes.some((n) => n.title === 'Evening pages 1')) { s.clearMonths(); s.seedDemo(); }
        const set = useStore.getState().set;
        set({ onboarded: true, settingsOpen: false, newFolderOpen: false, newFolderName: '', editing: false, selected: [] });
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
          case 'formats': useStore.getState().seedFormats(); set({ path: [{ name: 'note', id: byTitle('Sunday service') }] }); break;
          case 'formatLists': useStore.getState().seedFormats(); set({ path: [{ name: 'note', id: byTitle('Album night') }] }); break;
          case 'table': useStore.getState().seedFormats(); set({ path: [{ name: 'note', id: byTitle('TTG notes') }] }); break;
          case 'shelves': { const s2 = useStore.getState(); s2.addShelf('Home'); s2.addShelf('Work'); s2.shelve(['Hungkee', 'Inbox'], 'Work'); s2.shelve(['Lists', 'Poems'], 'Home'); set({ path: [] }); break; }
          case 'months': set({ path: [] }); break;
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
      const s = useStore.getState();
      if (s.settingsOpen) { (settingsBack.current ?? (() => s.set({ settingsOpen: false })))(); return true; }
      if (s.editing) { s.set({ editing: false, selected: [] }); return true; }
      if (s.path.length === 0) return false;
      s.pop();
      return true;
    });
    return () => sub.remove();
  }, []);

  if (!hydrated || (!fontsReady && !fontError)) return <View style={{ flex: 1, backgroundColor: colors.paper }} />;

  return (
    <VoiceProvider>
      <StatusBar style="dark" />
      {!onboarded ? <Onboarding key={`i${insets.top}:${insets.bottom}`} /> : (
        <View key={`i${insets.top}:${insets.bottom}`} ref={(v) => { stage.root = v; }} collapsable={false} onLayout={(e) => { stage.w = e.nativeEvent.layout.width; stage.h = e.nativeEvent.layout.height; }} style={{ flex: 1, backgroundColor: colors.paper, overflow: 'hidden' }}>
          <Pages path={path} />
        </View>
      )}
    </VoiceProvider>
  );
}
