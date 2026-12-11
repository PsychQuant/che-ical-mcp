#import "CheICalMCPObjC.h"

EKEvent * _Nullable CheICalEventWithIdentifier(EKEventStore *store, NSString *identifier,
                                               NSString * _Nullable * _Nonnull exceptionName) {
    @try {
        return [store eventWithIdentifier:identifier];
    } @catch (NSException *exception) {
        *exceptionName = exception.name ?: @"";
        return nil;
    }
}

static BOOL CheICalRespondsToTravelTime(EKEvent *event, BOOL setter) {
    if (![event respondsToSelector:NSSelectorFromString(@"travelTime")]) { return NO; }
    return !setter || [event respondsToSelector:NSSelectorFromString(@"setTravelTime:")];
}

BOOL CheICalEventTravelTime(EKEvent *event, NSTimeInterval *seconds, NSString * _Nullable * _Nonnull exceptionName) {
    @try {
        if (!CheICalRespondsToTravelTime(event, NO)) { return NO; }
        id value = [event valueForKey:@"travelTime"];
        if (![value isKindOfClass:[NSNumber class]]) { return NO; }
        *seconds = [(NSNumber *)value doubleValue];
        return YES;
    } @catch (NSException *exception) {
        *exceptionName = exception.name ?: @"";
        return NO;
    }
}

BOOL CheICalEventCanSetTravelTime(EKEvent *event) {
    @try {
        return CheICalRespondsToTravelTime(event, YES);
    } @catch (NSException *exception) {
        return NO;
    }
}

BOOL CheICalEventSetTravelTime(EKEvent *event, NSTimeInterval seconds, NSString * _Nullable * _Nonnull exceptionName) {
    @try {
        if (!CheICalRespondsToTravelTime(event, YES)) { return NO; }
        [event setValue:@(seconds) forKey:@"travelTime"];
        return YES;
    } @catch (NSException *exception) {
        *exceptionName = exception.name ?: @"";
        return NO;
    }
}
