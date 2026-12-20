//
//  CTingraPlayerStart.h
//  CTingraPlayerStart
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

#ifndef CTINGRA_PLAYER_START_H
#define CTINGRA_PLAYER_START_H

#import <AVFAudio/AVFAudio.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// The domain of the errors `CTingraPlayerStart` returns.
extern NSErrorDomain const CTingraPlayerStartErrorDomain;

/// Starts an `AVAudioPlayerNode`, returning an error where AVFAudio raises.
///
/// `-[AVAudioPlayerNode play]` waits for the output device's next I/O cycle
/// and raises an Objective-C exception when none arrives, as with a device
/// that has just reconnected. Swift cannot catch that exception, so it would
/// end the process. The running state of the engine does not predict it: the
/// engine still reports that it is running.
///
/// After an error, discard the engine and the player. An exception may have
/// left them in an undefined state.
@interface CTingraPlayerStart : NSObject

/// Starts the player with the best call the running macOS has:
/// `playAndReturnError:` on macOS 27 and later, `play` before that.
///
/// Can block for several seconds while AVFAudio waits for an I/O cycle.
///
/// @param player The player node, attached to a running engine.
/// @param error On return, why the player did not start.
/// @return Whether the player is playing.
+ (BOOL)startPlayer:(AVAudioPlayerNode *)player error:(NSError **)error;

/// Starts the player with `play`, the only call before macOS 27. Separate
/// from `startPlayer:error:` so tests reach it on every macOS.
///
/// @param player The player node, attached to a running engine.
/// @param error On return, why the player did not start.
/// @return Whether the player is playing.
+ (BOOL)startPlayerCatchingExceptions:(AVAudioPlayerNode *)player error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END

#endif /* CTINGRA_PLAYER_START_H */
