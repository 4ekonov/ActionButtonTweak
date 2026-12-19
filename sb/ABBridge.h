#import <Foundation/Foundation.h>
#ifdef __cplusplus
extern "C" {
#endif
BOOL ABPanelRingerMuted(void);          // real (software) ringer state
void ABPanelSetRingerMuted(BOOL muted); // set ringer state without triggering Action Button logic
void ABVolumePanelInit(void);
void ABShowVolumeStrip(void);
#ifdef __cplusplus
}
#endif
