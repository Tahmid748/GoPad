// GoPad's own start on an iPhone or iPad. The build puts this file into Godot's platform/ios folder.
// It makes sure there is a project in the app's folder in Files, then opens the editor on it.

#ifdef TOOLS_ENABLED

#import <Foundation/Foundation.h>
#import <TargetConditionals.h>

#include <cstring>

// Godot asks for these two when an app has plugins. GoPad has none.
void godot_apple_embedded_plugins_initialize() {}
void godot_apple_embedded_plugins_deinitialize() {}

static void put(NSString *p_from, NSString *p_to) {
	NSFileManager *fm = [NSFileManager defaultManager];
	NSError *error = nil;
	[fm createDirectoryAtPath:[p_to stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
	NSString *fresh = [p_to stringByAppendingString:@".new"]; // so stopping half way never leaves half a folder behind
	[fm removeItemAtPath:fresh error:nil];
	if (![fm copyItemAtPath:p_from toPath:fresh error:&error]) {
		NSLog(@"GoPad: couldn't copy %@: %@", p_from, error);
		return;
	}
	[fm removeItemAtPath:p_to error:nil];
	if (![fm moveItemAtPath:fresh toPath:p_to error:&error]) {
		NSLog(@"GoPad: couldn't place %@: %@", p_to, error);
	}
}

int gopad_start(int p_argc, char **r_args, int p_max) {
	NSFileManager *fm = [NSFileManager defaultManager];
	NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
	NSString *inside = [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent:@"sample"];
	NSString *project = [docs stringByAppendingPathComponent:@"Island"];
	NSString *build = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleVersion"] ?: @"0";
	NSUserDefaults *memory = [NSUserDefaults standardUserDefaults];

	if (![fm fileExistsAtPath:[project stringByAppendingPathComponent:@"project.godot"]]) {
		put(inside, project);
	} else if (![[memory stringForKey:@"gopad_build"] isEqualToString:build]) { // a newer app: new GoPad, same project
		put([inside stringByAppendingPathComponent:@"addons/gopad"], [project stringByAppendingPathComponent:@"addons/gopad"]);
	}
	[memory setObject:build forKey:@"gopad_build"];

	NSMutableArray<NSString *> *args = [@[ @"--editor", @"--path", project, @"--log-file", [docs stringByAppendingPathComponent:@"logs/gopad.log"] ] mutableCopy];
#if TARGET_OS_SIMULATOR
	[args addObjectsFromArray:@[ @"--rendering-method", @"gl_compatibility" ]]; // Godot can't use Metal there
#endif
	for (NSString *arg in args) {
		if (p_argc < p_max - 1) {
			r_args[p_argc++] = strdup([arg UTF8String]);
		}
	}
	r_args[p_argc] = nullptr;
	return p_argc;
}

#endif // TOOLS_ENABLED
