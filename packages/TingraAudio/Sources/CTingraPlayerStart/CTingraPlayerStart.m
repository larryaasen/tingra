//
//  CTingraPlayerStart.m
//  CTingraPlayerStart
//
//  Created by Larry Aasen on 2026-12-19.
//  Copyright © 2026 Larry Aasen.
//  SPDX-License-Identifier: MIT
//

#import "CTingraPlayerStart.h"

NSErrorDomain const CTingraPlayerStartErrorDomain = @"CTingraPlayerStart";

/// Builds the error for a player that did not start.
///
/// The reason becomes the localized description, because AVFAudio's own
/// errors describe themselves by code alone. Its closing period is dropped so
/// the caller can place it inside a sentence.
static NSError *PlayerStartError(NSString *_Nullable reason, NSError *_Nullable underlying) {
    NSString *text = reason.length > 0 ? reason : @"the player did not start";
    if ([text hasSuffix:@"."]) {
        text = [text substringToIndex:text.length - 1];
    }
    NSMutableDictionary<NSErrorUserInfoKey, id> *userInfo = [NSMutableDictionary dictionary];
    userInfo[NSLocalizedDescriptionKey] = text;
    userInfo[NSUnderlyingErrorKey] = underlying;
    return [NSError errorWithDomain:CTingraPlayerStartErrorDomain
                               code:underlying != nil ? underlying.code : -1
                           userInfo:userInfo];
}

/// The reason inside an AVFAudio error. AVFAudio puts it under `Reason`, an
/// undocumented key, so the localized description stands in when it is absent.
static NSString *ReasonInError(NSError *_Nullable error) {
    id reason = error.userInfo[@"Reason"];
    return [reason isKindOfClass:NSString.class] ? reason : error.localizedDescription;
}

@implementation CTingraPlayerStart

+ (BOOL)startPlayer:(AVAudioPlayerNode *)player error:(NSError **)error {
    if (@available(macOS 27.0, *)) {
        // Returns an error for a missing I/O cycle, but still raises for a
        // player with no engine.
        @try {
            NSError *playError = nil;
            if ([player playAndReturnError:&playError]) {
                return YES;
            }
            if (error != NULL) {
                *error = PlayerStartError(ReasonInError(playError), playError);
            }
        } @catch (NSException *exception) {
            if (error != NULL) {
                *error = PlayerStartError(exception.reason, nil);
            }
        }
        return NO;
    }
    return [self startPlayerCatchingExceptions:player error:error];
}

+ (BOOL)startPlayerCatchingExceptions:(AVAudioPlayerNode *)player error:(NSError **)error {
    @try {
        [player play];
    } @catch (NSException *exception) {
        if (error != NULL) {
            *error = PlayerStartError(exception.reason, nil);
        }
        return NO;
    }
    // `play` also returns without raising when the engine or its output unit
    // has stopped, leaving the player idle.
    if (!player.isPlaying) {
        if (error != NULL) {
            *error = PlayerStartError(@"the audio engine is not running", nil);
        }
        return NO;
    }
    return YES;
}

@end
