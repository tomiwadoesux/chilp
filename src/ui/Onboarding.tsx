import React, { useEffect, useRef, useState } from 'react';
import { Animated, Image, Text, View } from 'react-native';
import * as Haptics from 'expo-haptics';
import { colors, fonts } from './theme';
import { Icon, Logo, Press, TOP, BOTTOM } from './parts';
import { useStore } from '../store';
import { useVoice } from '../engine/voice';
import { startDeviceSetup, totalMb } from '../engine/setup';

const gb = (mb: number) => (mb >= 1000 ? `${(mb / 1000).toFixed(1)} GB` : `${Math.round(mb)} MB`);

/** First run: Welcome 1, Welcome 2, how it should run (cloud now, or a download), then Microphone. */
export function Onboarding() {
  const [page, setPage] = useState(0);
  const dl = useStore((s) => s.download);
  const { ask } = useVoice();
  const go = (p: number) => { void Haptics.selectionAsync(); setPage(p); };
  const st = useStore.getState();

  if (page === 0) return (
    <Page key="1" art={require('../../brand/swallows.png')} headline={'A notebook\nyou talk to.'} text="Hold one button and speak. Xchilp writes it down." dot={0} foot="Works straight away. A download is optional.">
      <Primary label="Continue" onPress={() => go(1)} />
    </Page>
  );
  if (page === 1) return (
    <Page key="2" art={require('../../brand/philosopher.png')} headline={'Say it once.\nIt is written.'} text="Lists, notes and poems land where they belong. Say “delete that” to take it back." dot={1} foot="Next, choose how Xchilp runs.">
      <Primary label="Continue" onPress={() => go(2)} />
    </Page>
  );
  if (page === 2) {
    const downloading = dl.state === 'downloading' || dl.state === 'loading';
    const pct = Math.round(dl.pct * 100);
    return (
      <Page key="3" art={require('../../brand/satellite.png')} headline="Getting ready" dot={2}
        text={downloading ? 'Downloading for this phone. You can start now; the cloud is used until it finishes.' : dl.state === 'ready' ? 'Downloaded. Xchilp now runs on this phone.' : dl.state === 'error' ? `The download failed: ${dl.error}` : 'Start now through the cloud, or download once so it runs on this phone with no connection.'}
        foot={downloading ? `${pct}% · ${gb((totalMb() * pct) / 100)} of ${gb(totalMb())}` : 'You can switch any time in Settings.'}
        progress={downloading ? dl.pct : undefined}>
        {dl.state === 'none' || dl.state === 'error' ? (
          <View style={{ gap: 10, alignItems: 'center' }}>
            <Primary label="Start with the cloud" icon="cloud" onPress={() => { st.set({ mode: 'cloud' }); go(3); }} />
            <Press onPress={() => { void Haptics.selectionAsync(); st.set({ mode: 'cloud' }); void startDeviceSetup(); }} style={{ height: 50, paddingHorizontal: 26, borderRadius: 25, borderWidth: 1.5, borderColor: colors.ink, flexDirection: 'row', alignItems: 'center', gap: 8 }}>
              <Icon name="phone" size={16} />
              <Text style={{ fontFamily: fonts.sansBold, fontSize: 15, color: colors.ink }}>{dl.state === 'error' ? 'Try the download again' : `Download for this phone · ${gb(totalMb())}`}</Text>
            </Press>
          </View>
        ) : <Primary label="Continue" onPress={() => go(3)} />}
      </Page>
    );
  }
  return (
    <Page key="4" art={require('../../brand/temple.png')} headline={'It listens only\nwhen you ask.'} text="Hold the button and let go when you are done, or tap to start and tap to stop. What you say in between becomes your notes." foot="Your phone will ask you to confirm.">
      <Primary label="Allow microphone" icon="mic" onPress={async () => { await ask(); void Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success); st.set({ onboarded: true }); }} />
    </Page>
  );
}

function Primary({ label, onPress, icon }: { label: string; onPress: () => void; icon?: 'cloud' | 'mic' }) {
  return (
    <Press onPress={onPress} label={label} style={{ alignSelf: 'center', height: 54, paddingHorizontal: 38, borderRadius: 27, backgroundColor: colors.ink, flexDirection: 'row', alignItems: 'center', gap: 8 }}>
      {icon && <Icon name={icon} size={17} color={colors.paper} />}
      <Text style={{ fontFamily: fonts.sansBold, fontSize: 16, color: colors.paper }}>{label}</Text>
      {!icon && <Icon name="chevR" size={14} width={2.6} color={colors.paper} />}
    </Press>
  );
}

function Page({ art, headline, text, dot, foot, progress, children }: { art: number; headline: string; text: string; dot?: number; foot: string; progress?: number; children: React.ReactNode }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { Animated.spring(v, { toValue: 1, tension: 90, friction: 16, useNativeDriver: true }).start(); }, []);
  return (
    <Animated.View style={{ flex: 1, backgroundColor: colors.paper, paddingHorizontal: 30, paddingTop: TOP + 2, paddingBottom: BOTTOM + 14, alignItems: 'center', opacity: v, transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [12, 0] }) }] }}>
      <Logo size={34} />
      <Text style={{ fontFamily: fonts.serifBold, fontSize: 19, color: colors.ink, marginTop: 5 }}>Xchilp</Text>
      <Image source={art} resizeMode="contain" accessible={false} style={{ flex: 1, width: '100%', marginVertical: 14 }} />
      <Text style={{ fontFamily: fonts.serifBold, fontSize: 38, lineHeight: 42, color: colors.text, textAlign: 'center' }}>{headline}</Text>
      <Text style={{ fontFamily: fonts.sans, fontSize: 16, lineHeight: 24, color: colors.inkSoft, textAlign: 'center', maxWidth: 310, marginTop: 12, marginBottom: 20 }}>{text}</Text>
      {progress !== undefined ? (
        <View style={{ width: 220, height: 4, borderRadius: 2, backgroundColor: 'rgba(25,56,130,0.16)', overflow: 'hidden', marginBottom: 20 }}><View style={{ height: 4, width: `${Math.round(progress * 100)}%`, backgroundColor: colors.ink }} /></View>
      ) : dot !== undefined ? (
        <View style={{ flexDirection: 'row', gap: 6, marginBottom: 20 }} accessibilityLabel={`Page ${dot + 1} of 3`}>
          {[0, 1, 2].map((i) => <View key={i} style={{ width: i === dot ? 20 : 6, height: 6, borderRadius: 3, backgroundColor: i === dot ? colors.ink : 'rgba(25,56,130,0.2)' }} />)}
        </View>
      ) : null}
      {children}
      <Text style={{ fontFamily: fonts.sans, fontSize: 12.5, color: colors.inkSoft, textAlign: 'center', marginTop: 14 }}>{foot}</Text>
    </Animated.View>
  );
}
