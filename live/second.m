#import <Cocoa/Cocoa.h>

// A second display that does not exist, for as long as this runs. Only the live tests use it.
@interface CGVirtualDisplayDescriptor : NSObject
@property(retain) dispatch_queue_t queue;
@property(retain) NSString *name;
@property unsigned int maxPixelsWide, maxPixelsHigh, productID, vendorID, serialNum;
@property CGSize sizeInMillimeters;
@end
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)rate;
@end
@interface CGVirtualDisplaySettings : NSObject
@property(retain) NSArray *modes;
@property unsigned int hiDPI;
@end
@interface CGVirtualDisplay : NSObject
@property(readonly) unsigned int displayID;
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
@end

int main(void) {
  @autoreleasepool {
    if (!getenv("GITHUB_ACTIONS")) return 2;
    [NSApplication sharedApplication];
    CGVirtualDisplayDescriptor *descriptor = [NSClassFromString(@"CGVirtualDisplayDescriptor") new];
    if (!descriptor) return 1;
    descriptor.queue = dispatch_get_main_queue();
    descriptor.name = @"Second";
    descriptor.maxPixelsWide = 3840;
    descriptor.maxPixelsHigh = 2160;
    descriptor.sizeInMillimeters = CGSizeMake(600, 340);
    descriptor.productID = 1;
    descriptor.vendorID = 1;
    descriptor.serialNum = 1;
    CGVirtualDisplay *display =
        [[NSClassFromString(@"CGVirtualDisplay") alloc] initWithDescriptor:descriptor];
    CGVirtualDisplaySettings *settings = [NSClassFromString(@"CGVirtualDisplaySettings") new];
    settings.hiDPI = 1;
    NSMutableArray *modes = [NSMutableArray new];
    for (NSArray<NSNumber *> *size in @[ @[ @3840, @2160 ], @[ @2560, @1440 ], @[ @1920, @1080 ] ])
      [modes addObject:[[NSClassFromString(@"CGVirtualDisplayMode") alloc]
                           initWithWidth:size[0].unsignedIntValue
                                  height:size[1].unsignedIntValue
                             refreshRate:60]];
    settings.modes = modes;
    if (![display applySettings:settings]) return 1;
    printf("%u\n", display.displayID);
    fflush(stdout);
    [NSApp run];
  }
  return 0;
}
