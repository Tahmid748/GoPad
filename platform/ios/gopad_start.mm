// GoPad's own start on an iPhone or iPad. The build puts this file into Godot's platform/ios folder.
// It shows your projects, and a loading screen while Godot starts with the one you pick.
// Godot itself only starts then, because it can open one project each time the app runs.

#ifdef TOOLS_ENABLED

#import "gopad.h"

#import "drivers/apple_embedded/godot_app_delegate_service_apple_embedded.h"
#import "drivers/apple_embedded/godot_view_controller.h"

#import <Foundation/Foundation.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <QuartzCore/QuartzCore.h>
#import <TargetConditionals.h>

#include "thirdparty/minizip/unzip.h"

#include <cstdlib>
#include <cstring>

// Godot asks for these two when an app has plugins. GoPad has none.
void godot_apple_embedded_plugins_initialize() {}
void godot_apple_embedded_plugins_deinitialize() {}

extern void gopad_boot(); // in godot_app_delegate_service_apple_embedded.mm: starts Godot
extern void gopad_focus();
extern void (*gopad_progress)(const char *p_label, float p_part); // in editor_node.cpp: how far importing is

static NSString *const KINDS[] = { @"3D game", @"2D game", @"Island sample", @"Empty" };
static NSString *const PICTURES[] = { @"3d", @"2d", @"island", @"" };
static NSString *const ABOUT[] = { @"Physics, animation, lights and more", @"Tiles, coins, slimes and springs", @"A small finished game to take apart", @"Nothing in it yet" };
static const int TEMPLATES = 3; // the ones with a picture. They are also on the first screen, after New project
static NSString *const PLUGIN = @"\"res://addons/gopad/plugin.cfg\"";
static NSString *chosen = nil; // the project to open
static NSArray<NSString *> *extra = nil; // only for tests

static UIColor *ink(uint32_t p_rgb) {
	return [UIColor colorWithRed:((p_rgb >> 16) & 255) / 255.0 green:((p_rgb >> 8) & 255) / 255.0 blue:(p_rgb & 255) / 255.0 alpha:1];
}
#define PANEL ink(0x151d2e)
#define FIELD ink(0x232d42)
#define INK ink(0xe4e4ea)
#define SUB ink(0x9ba4b7)
#define ACCENT ink(0xb4adcb)

#pragma mark - Files

static NSFileManager *files() { return [NSFileManager defaultManager]; }
static NSString *docs() { return [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject]; }
static NSString *in_app(NSString *p_name) { return [[[NSBundle mainBundle] resourcePath] stringByAppendingPathComponent:p_name]; }
static NSString *build_number() { return [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleVersion"] ?: @"0"; }
static NSString *project_file(NSString *p_dir) { return [p_dir stringByAppendingPathComponent:@"project.godot"]; }

static BOOL put(NSString *p_from, NSString *p_to) {
	NSError *error = nil;
	[files() createDirectoryAtPath:[p_to stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
	NSString *fresh = [p_to stringByAppendingString:@".new"]; // so stopping half way never leaves half a folder behind
	[files() removeItemAtPath:fresh error:nil];
	if (![files() copyItemAtPath:p_from toPath:fresh error:&error]) {
		NSLog(@"GoPad: couldn't copy %@: %@", p_from, error);
		return NO;
	}
	[files() removeItemAtPath:p_to error:nil];
	if (![files() moveItemAtPath:fresh toPath:p_to error:&error]) {
		NSLog(@"GoPad: couldn't place %@: %@", p_to, error);
		return NO;
	}
	return YES;
}

static NSString *text_of(NSString *p_file) { return [NSString stringWithContentsOfFile:p_file encoding:NSUTF8StringEncoding error:nil]; }

static NSRange line_of(NSString *p_text, NSString *p_pattern) {
	return [p_text rangeOfString:[@"(?m)^" stringByAppendingString:p_pattern] options:NSRegularExpressionSearch];
}

static NSString *name_of(NSString *p_dir) {
	NSString *text = text_of(project_file(p_dir)) ?: @"";
	NSRange at = line_of(text, @"config/name=\".*\"\\s*$");
	if (at.location == NSNotFound) {
		return [p_dir lastPathComponent];
	}
	NSString *line = [[text substringWithRange:at] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	NSString *name = [line substringWithRange:NSMakeRange(13, line.length - 14)];
	name = [[name stringByReplacingOccurrencesOfString:@"\\\"" withString:@"\""] stringByReplacingOccurrencesOfString:@"\\\\" withString:@"\\"];
	return name.length > 0 ? name : [p_dir lastPathComponent];
}

static BOOL set_name(NSString *p_dir, NSString *p_name) {
	NSString *text = text_of(project_file(p_dir));
	if (!text) {
		return NO;
	}
	NSString *safe = [[p_name stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
	NSString *line = [NSString stringWithFormat:@"config/name=\"%@\"", safe];
	NSRange at = line_of(text, @"config/name=.*$");
	NSRange section = line_of(text, @"\\[application\\]\\s*$");
	if (at.location != NSNotFound) {
		text = [text stringByReplacingCharactersInRange:at withString:line];
	} else if (section.location != NSNotFound) {
		text = [text stringByReplacingCharactersInRange:NSMakeRange(section.location, 13) withString:[@"[application]\n\n" stringByAppendingString:line]];
	} else {
		text = [text stringByAppendingFormat:@"\n[application]\n\n%@\n", line];
	}
	return [text writeToFile:project_file(p_dir) atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static NSString *free_folder(NSString *p_name) {
	NSMutableCharacterSet *bad = [NSMutableCharacterSet characterSetWithCharactersInString:@"/\\:*?\"<>|"];
	[bad formUnionWithCharacterSet:[NSCharacterSet controlCharacterSet]];
	NSString *name = [[p_name componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
	name = [name stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@". "]];
	if (name.length == 0) {
		name = @"Project";
	}
	NSString *path = [docs() stringByAppendingPathComponent:name];
	for (int i = 2; [files() fileExistsAtPath:path]; i++) {
		path = [docs() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@ %d", name, i]];
	}
	return path;
}

static BOOL has_gopad(NSString *p_dir) { return [files() fileExistsAtPath:[p_dir stringByAppendingPathComponent:@"addons/gopad/plugin.cfg"]]; }

// Why GoPad can't open it, or nil.
static NSString *trouble(NSString *p_dir) {
	NSString *text = text_of(project_file(p_dir)) ?: @"";
	NSRange at = line_of(text, @"config_version=\\d+");
	if (at.location == NSNotFound || [[text substringWithRange:NSMakeRange(at.location + 15, at.length - 15)] intValue] < 5) {
		return @"It was made with Godot 3. Open it once in Godot 4 on a computer first.";
	}
	NSRange features = line_of(text, @"config/features=.*\"C#\"");
	return features.location != NSNotFound ? @"It uses C#, which can't run on an iPad or iPhone." : nil;
}

// Gives a project this app's GoPad and switches it on. Touches nothing else in it.
static BOOL prepare(NSString *p_dir) {
	NSUserDefaults *memory = [NSUserDefaults standardUserDefaults];
	NSMutableDictionary *builds = [([memory dictionaryForKey:@"gopad_builds"] ?: @{}) mutableCopy];
	NSString *key = [p_dir lastPathComponent];
	if (!has_gopad(p_dir) || ![builds[key] isEqual:build_number()]) {
		if (!put(in_app(@"sample/addons/gopad"), [p_dir stringByAppendingPathComponent:@"addons/gopad"])) {
			return NO;
		}
		builds[key] = build_number();
		[memory setObject:builds forKey:@"gopad_builds"];
	}
	NSString *text = text_of(project_file(p_dir));
	if (!text) {
		return NO;
	}
	if ([text containsString:PLUGIN]) {
		return YES;
	}
	NSRange at = line_of(text, @"enabled=PackedStringArray\\(");
	if (at.location != NSNotFound) {
		NSUInteger end = NSMaxRange(at);
		BOOL empty = end < text.length && [text characterAtIndex:end] == ')';
		text = [text stringByReplacingCharactersInRange:NSMakeRange(end, 0) withString:empty ? PLUGIN : [PLUGIN stringByAppendingString:@", "]];
	} else {
		text = [text stringByAppendingFormat:@"\n\n[editor_plugins]\n\nenabled=PackedStringArray(%@)\n", PLUGIN];
	}
	return [text writeToFile:project_file(p_dir) atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static NSString *make_project(NSString *p_kind, NSString *p_name) {
	NSString *to = free_folder(p_name);
	if (!put([in_app(@"new") stringByAppendingPathComponent:p_kind], to) || !set_name(to, p_name)) {
		return nil;
	}
	return to;
}

static NSString *copy_project(NSString *p_dir, NSString *p_name) {
	NSString *to = free_folder(p_name);
	if (!put(p_dir, to)) {
		return nil;
	}
	[files() removeItemAtPath:[to stringByAppendingPathComponent:@".godot"] error:nil]; // Godot makes it again
	set_name(to, p_name);
	return to;
}

static BOOL is_unsafe(NSString *p_name) {
	return [p_name hasPrefix:@"/"] || [p_name containsString:@"\\"] || [p_name containsString:@":"] || [[p_name componentsSeparatedByString:@"/"] containsObject:@".."];
}

// Godot's minizip can't open files by itself, and Godot isn't running yet to do it.
static unzFile open_zip(const char *p_path) {
	zlib_filefunc64_def io = {};
	io.zopen64_file = [](voidpf, const void *p_name, int) -> voidpf { return fopen((const char *)p_name, "rb"); };
	io.zread_file = [](voidpf, voidpf p_file, void *r_to, uLong p_size) -> uLong { return fread(r_to, 1, p_size, (FILE *)p_file); };
	io.ztell64_file = [](voidpf, voidpf p_file) -> ZPOS64_T { return ftello((FILE *)p_file); };
	io.zseek64_file = [](voidpf, voidpf p_file, ZPOS64_T p_to, int p_from) -> long {
		int from = p_from == ZLIB_FILEFUNC_SEEK_END ? SEEK_END : (p_from == ZLIB_FILEFUNC_SEEK_CUR ? SEEK_CUR : SEEK_SET);
		return fseeko((FILE *)p_file, (off_t)p_to, from);
	};
	io.zclose_file = [](voidpf, voidpf p_file) -> int { return fclose((FILE *)p_file); };
	io.zerror_file = [](voidpf, voidpf p_file) -> int { return ferror((FILE *)p_file); };
	return unzOpen2_64(p_path, &io);
}

static NSString *entry_name(unzFile p_zip) {
	char name[4096];
	if (unzGetCurrentFileInfo64(p_zip, nullptr, name, sizeof(name) - 1, nullptr, 0, nullptr, 0) != UNZ_OK) {
		return nil;
	}
	name[sizeof(name) - 1] = 0;
	return [NSString stringWithUTF8String:name];
}

static BOOL write_entry(unzFile p_zip, NSString *p_to) {
	[files() createDirectoryAtPath:[p_to stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
	FILE *out = fopen([p_to fileSystemRepresentation], "wb");
	if (!out || unzOpenCurrentFile(p_zip) != UNZ_OK) {
		if (out) {
			fclose(out);
		}
		return NO;
	}
	NSMutableData *room = [NSMutableData dataWithLength:1 << 16];
	int got = 0;
	BOOL good = YES;
	while (good && (got = unzReadCurrentFile(p_zip, room.mutableBytes, (unsigned)room.length)) > 0) {
		good = fwrite(room.bytes, 1, (size_t)got, out) == (size_t)got;
	}
	good = unzCloseCurrentFile(p_zip) == UNZ_OK && got == 0 && good; // closing also checks that it is undamaged
	return fclose(out) == 0 && good;
}

// Unpacks a project's ZIP into a new project, by the same rules as project_archive.gd.
// Returns its folder, or an NSError with words to show.
static id unzip_project(NSString *p_zip) {
	NSError * (^refuse)(NSString *) = ^(NSString *why) { return [NSError errorWithDomain:@"GoPad" code:1 userInfo:@{ NSLocalizedDescriptionKey : why }]; };
	unzFile zip = open_zip([p_zip fileSystemRepresentation]);
	if (!zip) {
		return refuse(@"That isn't a ZIP file, or it is damaged.");
	}
	NSString *top = nil;
	for (int at = unzGoToFirstFile(zip); at == UNZ_OK; at = unzGoToNextFile(zip)) {
		NSString *name = entry_name(zip);
		if ([[name lastPathComponent] isEqualToString:@"project.godot"] && ![name containsString:@"addons/"] && ![name hasSuffix:@"/"]) {
			NSString *folder = [name substringToIndex:name.length - 13];
			if (!top || [folder componentsSeparatedByString:@"/"].count < [top componentsSeparatedByString:@"/"].count) {
				top = folder;
			}
		}
	}
	if (!top) {
		unzClose(zip);
		return refuse(@"There is no Godot project in that ZIP file.");
	}
	NSString *to = free_folder(top.length > 0 ? [top lastPathComponent] : [[p_zip lastPathComponent] stringByDeletingPathExtension]);
	NSString *half = [to stringByAppendingString:@".new"];
	[files() removeItemAtPath:half error:nil];
	NSString *why = nil;
	for (int at = unzGoToFirstFile(zip); at == UNZ_OK && !why; at = unzGoToNextFile(zip)) {
		NSString *name = entry_name(zip);
		if (!name) {
			why = @"That ZIP file is damaged.";
			break;
		}
		if (![name hasPrefix:top] || [name hasSuffix:@"/"]) {
			continue;
		}
		name = [name substringFromIndex:top.length];
		if (is_unsafe(name)) {
			why = @"That ZIP file would put files outside the project, so it wasn't opened.";
		} else if (![name hasPrefix:@".godot/"] && ![name hasPrefix:@".git/"] && !write_entry(zip, [half stringByAppendingPathComponent:name])) {
			why = @"It couldn't be unpacked. The ZIP file may be damaged, or this device may be full.";
		}
	}
	unzClose(zip);
	why = why ?: trouble(half);
	if (!why && ![files() moveItemAtPath:half toPath:to error:nil]) {
		why = @"It couldn't be unpacked.";
	}
	if (why) {
		[files() removeItemAtPath:half error:nil];
		return refuse(why);
	}
	return to;
}

static void remember_opened(NSString *p_dir) {
	NSUserDefaults *memory = [NSUserDefaults standardUserDefaults];
	NSMutableDictionary *opened = [([memory dictionaryForKey:@"gopad_opened"] ?: @{}) mutableCopy];
	opened[[p_dir lastPathComponent]] = [NSDate date];
	[memory setObject:opened forKey:@"gopad_opened"];
}

static NSDate *when_opened(NSString *p_dir) {
	return [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"gopad_opened"][[p_dir lastPathComponent]];
}

static NSArray<NSString *> *projects() { // newest first
	NSMutableArray<NSString *> *out = [NSMutableArray array];
	for (NSString *name in [files() contentsOfDirectoryAtPath:docs() error:nil]) {
		NSString *path = [docs() stringByAppendingPathComponent:name];
		if (![name hasSuffix:@".new"] && [files() fileExistsAtPath:project_file(path)]) {
			[out addObject:path];
		}
	}
	return [out sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
		NSDate *x = when_opened(a) ?: [NSDate distantPast];
		NSDate *y = when_opened(b) ?: [NSDate distantPast];
		NSComparisonResult order = [y compare:x];
		return order != NSOrderedSame ? order : [a localizedStandardCompare:b];
	}];
}

static NSString *days_ago(NSDate *p_date) {
	if (!p_date) {
		return @"Not opened yet";
	}
	NSCalendar *calendar = [NSCalendar currentCalendar];
	NSInteger days = [calendar components:NSCalendarUnitDay fromDate:[calendar startOfDayForDate:p_date] toDate:[calendar startOfDayForDate:[NSDate date]] options:0].day;
	return days <= 0 ? @"Today" : days == 1 ? @"Yesterday" : [NSString stringWithFormat:@"%ld days ago", (long)days];
}

#pragma mark - The loading screen
// Its ring keeps turning while Godot is busy, because iOS moves it, not GoPad.

@interface GoPadLoading : UIView
@property(strong, nonatomic) UILabel *title;
@property(strong, nonatomic) UILabel *note;
@property(strong, nonatomic) CAShapeLayer *ring;
@property(strong, nonatomic) CALayer *track;
@property(strong, nonatomic) CALayer *fill;
@property(strong, nonatomic) UIImageView *icon;
@end

static __weak GoPadLoading *shown = nil;

@implementation GoPadLoading

- (instancetype)initWithFrame:(CGRect)p_frame title:(NSString *)p_title {
	self = [super initWithFrame:p_frame];
	if (self) {
		self.backgroundColor = PANEL;
		self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
		self.icon = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Icon60x60"]];
		self.icon.contentMode = UIViewContentModeScaleAspectFit;
		self.icon.layer.cornerRadius = 22;
		self.icon.layer.cornerCurve = kCACornerCurveContinuous;
		self.icon.clipsToBounds = YES;
		[self addSubview:self.icon];
		self.title = [self words:p_title size:24 weight:UIFontWeightBold color:INK];
		self.note = [self words:@"" size:15 weight:UIFontWeightRegular color:SUB];

		self.ring = [CAShapeLayer layer];
		self.ring.bounds = CGRectMake(0, 0, 34, 34);
		self.ring.path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(17, 17) radius:15 startAngle:0 endAngle:1.7 clockwise:YES].CGPath;
		self.ring.strokeColor = ACCENT.CGColor;
		self.ring.fillColor = nil;
		self.ring.lineWidth = 4;
		self.ring.lineCap = kCALineCapRound;
		[self.layer addSublayer:self.ring];
		[self turn];

		self.track = [CALayer layer];
		self.track.backgroundColor = FIELD.CGColor;
		self.track.cornerRadius = 1;
		self.track.hidden = YES;
		self.fill = [CALayer layer];
		self.fill.backgroundColor = ACCENT.CGColor;
		self.fill.cornerRadius = 1;
		[self.track addSublayer:self.fill];
		[self.layer addSublayer:self.track];
		[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(turn) name:UIApplicationDidBecomeActiveNotification object:nil]; // iOS stops it when the app is left
	}
	return self;
}

- (void)dealloc {
	[[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UILabel *)words:(NSString *)p_text size:(CGFloat)p_size weight:(UIFontWeight)p_weight color:(UIColor *)p_color {
	UILabel *l = [[UILabel alloc] init];
	l.text = p_text;
	l.font = [UIFont systemFontOfSize:p_size weight:p_weight];
	l.textColor = p_color;
	l.textAlignment = NSTextAlignmentCenter;
	[self addSubview:l];
	return l;
}

- (void)turn {
	CABasicAnimation *spin = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
	spin.byValue = @(M_PI * 2);
	spin.duration = 0.9;
	spin.repeatCount = HUGE_VALF;
	spin.removedOnCompletion = NO;
	[self.ring addAnimation:spin forKey:@"turn"];
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat w = self.bounds.size.width, x = w / 2, y = self.bounds.size.height / 2;
	self.icon.frame = CGRectMake(x - 48, y - 150, 96, 96);
	self.title.frame = CGRectMake(24, y - 34, w - 48, 32);
	self.ring.position = CGPointMake(x, y + 38);
	CGFloat wide = MIN(280, w - 80);
	self.track.frame = CGRectMake(x - wide / 2, y + 34, wide, 8);
	self.note.frame = CGRectMake(24, y + 66, w - 48, 22);
}

- (void)to:(float)p_part note:(NSString *)p_note {
	[CATransaction begin];
	[CATransaction setDisableActions:YES];
	self.note.text = p_note;
	self.track.hidden = p_part < 0;
	self.ring.hidden = p_part >= 0;
	self.fill.frame = CGRectMake(0, 0, MAX(8, self.track.bounds.size.width * MIN(MAX(p_part, 0), 1)), 8);
	[self.note.layer displayIfNeeded];
	[CATransaction commit];
	[CATransaction flush]; // Godot is busy on this same thread, so send it to the screen now
}

@end

static void on_progress(const char *p_label, float p_part) {
	if (shown && [NSThread isMainThread]) {
		[shown to:p_part note:p_part < 0 ? @"" : @"Getting pictures, models and sounds ready"];
	}
}

#pragma mark - The projects

@interface GoPadCard : UICollectionViewCell
@property(strong, nonatomic) UIImageView *picture;
@property(strong, nonatomic) UILabel *name;
@property(strong, nonatomic) UILabel *when;
@property(strong, nonatomic) UIButton *more;
@end

@implementation GoPadCard

- (instancetype)initWithFrame:(CGRect)p_frame {
	self = [super initWithFrame:p_frame];
	if (self) {
		self.contentView.backgroundColor = FIELD;
		self.contentView.layer.cornerRadius = 3;
		self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
		self.contentView.clipsToBounds = YES;
		self.picture = [[UIImageView alloc] init];
		self.picture.clipsToBounds = YES;
		self.picture.layer.cornerRadius = 2;
		self.picture.backgroundColor = ink(0x1b2437);
		self.name = [[UILabel alloc] init];
		self.name.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
		self.name.textColor = INK;
		self.when = [[UILabel alloc] init];
		self.when.font = [UIFont systemFontOfSize:14];
		self.when.textColor = SUB;
		self.more = [UIButton buttonWithType:UIButtonTypeSystem];
		[self.more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
		self.more.tintColor = INK;
		self.more.backgroundColor = [PANEL colorWithAlphaComponent:0.85];
		self.more.layer.cornerRadius = 3;
		self.more.showsMenuAsPrimaryAction = YES;
		self.more.accessibilityLabel = @"More";
		for (UIView *v in @[ self.picture, self.name, self.when, self.more ]) {
			[self.contentView addSubview:v];
		}
	}
	return self;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat w = self.contentView.bounds.size.width, h = self.contentView.bounds.size.height;
	self.picture.frame = CGRectMake(8, 8, w - 16, h - 72);
	self.name.frame = CGRectMake(14, h - 58, w - 28, 24);
	self.when.frame = CGRectMake(14, h - 34, w - 28, 20);
	self.more.frame = CGRectMake(w - 58, 14, 44, 44);
}

- (void)setHighlighted:(BOOL)p_on {
	[super setHighlighted:p_on];
	self.contentView.alpha = p_on ? 0.7 : 1;
}

@end

static UIImage *kind_picture(int p_i) {
	return PICTURES[p_i].length > 0 ? [UIImage imageWithContentsOfFile:in_app([NSString stringWithFormat:@"sample/addons/gopad/icons/%@.webp", PICTURES[p_i]])] : nil;
}

// What a new project can start from, each with its picture.
@interface GoPadKinds : UIViewController
@property(copy, nonatomic) void (^then)(NSString *kind);
@end

@implementation GoPadKinds

- (void)viewDidLoad {
	[super viewDidLoad];
	self.view.backgroundColor = PANEL;
	UILabel *title = [[UILabel alloc] init];
	title.text = @"New project";
	title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
	title.textColor = INK;
	UIButton *shut = [UIButton buttonWithType:UIButtonTypeSystem];
	[shut setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
	shut.tintColor = INK;
	shut.accessibilityLabel = @"Close";
	[shut addTarget:self action:@selector(shut) forControlEvents:UIControlEventTouchUpInside];
	UIStackView *rows = [[UIStackView alloc] init];
	rows.axis = UILayoutConstraintAxisVertical;
	rows.spacing = 12;
	for (int i = 0; i < 4; i++) {
		[rows addArrangedSubview:[self row:i]];
	}
	UIScrollView *scroll = [[UIScrollView alloc] init];
	[scroll addSubview:rows];
	for (UIView *v in @[ title, shut, scroll ]) {
		v.translatesAutoresizingMaskIntoConstraints = NO;
		[self.view addSubview:v];
	}
	rows.translatesAutoresizingMaskIntoConstraints = NO;
	UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
	[NSLayoutConstraint activateConstraints:@[
		[title.topAnchor constraintEqualToAnchor:safe.topAnchor constant:20],
		[title.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
		[shut.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
		[shut.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-10],
		[shut.widthAnchor constraintEqualToConstant:48],
		[shut.heightAnchor constraintEqualToConstant:48],
		[scroll.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:18],
		[scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
		[scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
		[scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
		[rows.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
		[rows.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-24],
		[rows.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
		[rows.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
		[rows.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40],
	]];
}

- (void)shut {
	[self dismissViewControllerAnimated:YES completion:nil];
}

- (UIView *)row:(int)p_i {
	UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
	row.backgroundColor = FIELD;
	row.layer.cornerRadius = 3;
	row.layer.cornerCurve = kCACornerCurveContinuous;
	row.accessibilityLabel = KINDS[p_i];
	UIImageView *picture = [[UIImageView alloc] init];
	UIImage *seen = kind_picture(p_i);
	picture.image = seen ?: [UIImage systemImageNamed:@"square.dashed"];
	picture.contentMode = seen ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
	picture.tintColor = SUB;
	picture.backgroundColor = ink(0x1b2437);
	picture.layer.cornerRadius = 2;
	picture.clipsToBounds = YES;
	UILabel *name = [[UILabel alloc] init];
	name.text = KINDS[p_i];
	name.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
	name.textColor = INK;
	UILabel *more = [[UILabel alloc] init];
	more.text = ABOUT[p_i];
	more.font = [UIFont systemFontOfSize:14];
	more.textColor = SUB;
	more.numberOfLines = 0;
	UIStackView *words = [[UIStackView alloc] initWithArrangedSubviews:@[ name, more ]];
	words.axis = UILayoutConstraintAxisVertical;
	words.spacing = 4;
	words.userInteractionEnabled = NO;
	for (UIView *v in @[ picture, words ]) {
		v.translatesAutoresizingMaskIntoConstraints = NO;
		[row addSubview:v];
	}
	[NSLayoutConstraint activateConstraints:@[
		[row.heightAnchor constraintEqualToConstant:104],
		[picture.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:8],
		[picture.topAnchor constraintEqualToAnchor:row.topAnchor constant:8],
		[picture.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-8],
		[picture.widthAnchor constraintEqualToConstant:132],
		[words.leadingAnchor constraintEqualToAnchor:picture.trailingAnchor constant:14],
		[words.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
		[words.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
	]];
	NSString *kind = KINDS[p_i];
	__weak GoPadKinds *me = self;
	[row addAction:[UIAction actionWithHandler:^(UIAction *a) {
		void (^then)(NSString *) = me.then;
		[me dismissViewControllerAnimated:YES completion:^{
			if (then) {
				then(kind);
			}
		}];
	}] forControlEvents:UIControlEventTouchUpInside];
	return row;
}

@end

@interface GoPadRoot : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, PHPickerViewControllerDelegate, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate>
@property(strong, nonatomic) UICollectionView *grid;
@property(strong, nonatomic) UILabel *heading;
@property(strong, nonatomic) UIImageView *logo;
@property(strong, nonatomic) UIButton *zip;
@property(strong, nonatomic) NSArray<NSString *> *list;
@property(assign, nonatomic) BOOL started;
@property(assign, nonatomic) int waited;
@end

@implementation GoPadRoot

- (void)viewDidLoad {
	[super viewDidLoad];
	self.view.backgroundColor = PANEL;
	self.heading = [[UILabel alloc] init];
	self.heading.text = @"GoPad Engine";
	UIFontDescriptor *round = [[UIFont systemFontOfSize:30 weight:UIFontWeightBold].fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
	self.heading.font = round ? [UIFont fontWithDescriptor:round size:30] : [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
	self.heading.adjustsFontSizeToFitWidth = YES;
	self.heading.textColor = INK;
	[self.view addSubview:self.heading];
	self.logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Icon60x60"]];
	self.logo.layer.cornerRadius = 10;
	self.logo.layer.cornerCurve = kCACornerCurveContinuous;
	self.logo.clipsToBounds = YES;
	[self.view addSubview:self.logo];
	self.zip = [UIButton buttonWithType:UIButtonTypeSystem];
	[self.zip setTitle:@"Open a ZIP" forState:UIControlStateNormal];
	self.zip.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
	self.zip.tintColor = INK;
	self.zip.backgroundColor = FIELD;
	self.zip.layer.cornerRadius = 3;
	[self.zip addTarget:self action:@selector(pick_zip) forControlEvents:UIControlEventTouchUpInside];
	[self.view addSubview:self.zip];
	[UIView appearanceWhenContainedInInstancesOfClasses:@[ UIAlertController.class ]].tintColor = ACCENT;
	UICollectionViewFlowLayout *flow = [[UICollectionViewFlowLayout alloc] init];
	flow.minimumInteritemSpacing = 14;
	flow.minimumLineSpacing = 14;
	self.grid = [[UICollectionView alloc] initWithFrame:self.view.bounds collectionViewLayout:flow];
	self.grid.backgroundColor = UIColor.clearColor;
	self.grid.alwaysBounceVertical = YES;
	self.grid.dataSource = self;
	self.grid.delegate = self;
	[self.grid registerClass:[GoPadCard class] forCellWithReuseIdentifier:@"card"];
	[self.view addSubview:self.grid];
	[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(look) name:UIApplicationDidBecomeActiveNotification object:nil]; // you may have put a project there with the Files app
	[self first];
}

// What to do as the app opens: go on with the project GoPad was told to open next, or show them all.
- (void)first {
	NSUserDefaults *memory = [NSUserDefaults standardUserDefaults];
	NSString *island = [docs() stringByAppendingPathComponent:@"Island"];
	if (![memory boolForKey:@"gopad_sampled"]) { // once: deleting it stays deleted
		if ([files() fileExistsAtPath:project_file(island)] || put(in_app(@"new/Island sample"), island)) {
			set_name(island, name_of(island));
			[memory setBool:YES forKey:@"gopad_sampled"];
		}
	}
	NSString *next = [docs() stringByAppendingPathComponent:@".gopad_next"];
	NSString *want = [text_of(next) stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
	[files() removeItemAtPath:next error:nil];
	NSArray<NSString *> *args = [[NSProcessInfo processInfo] arguments];
	NSUInteger at = [args indexOfObject:@"--gopad-open"];
	if (at != NSNotFound && at + 1 < args.count) {
		want = args[at + 1];
		extra = [args subarrayWithRange:NSMakeRange(at + 2, args.count - at - 2)];
	}
	[self look];
	if ([args containsObject:@"--gopad-kinds"]) { // only for a picture of that page
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self make]; });
	}
	at = [args indexOfObject:@"--gopad-zip"]; // only for tests
	if (at != NSNotFound && at + 1 < args.count) {
		NSString *zip = [docs() stringByAppendingPathComponent:args[at + 1]];
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self unzip:zip]; });
	}
	if (want.length > 0) {
		NSString *path = [docs() stringByAppendingPathComponent:[want lastPathComponent]];
		if ([files() fileExistsAtPath:project_file(path)] && !trouble(path)) {
			[self open:path];
		}
	}
}

- (void)look {
	if (self.started) {
		return;
	}
	self.list = projects();
	[self.grid reloadData];
}

- (void)viewDidLayoutSubviews {
	[super viewDidLayoutSubviews];
	UIEdgeInsets safe = self.view.safeAreaInsets;
	CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;
	CGFloat side = w < 500 ? 16 : 28;
	self.logo.frame = CGRectMake(safe.left + side, safe.top + 19, 44, 44);
	self.heading.frame = CGRectMake(safe.left + side + 56, safe.top + 20, w - safe.left - safe.right - side * 2 - 56 - 132, 42);
	self.zip.frame = CGRectMake(w - safe.right - side - 120, safe.top + 17, 120, 48);
	CGFloat top = CGRectGetMaxY(self.heading.frame) + 14;
	self.grid.frame = CGRectMake(0, top, w, h - top);
	self.grid.contentInset = UIEdgeInsetsMake(4, safe.left + side, safe.bottom + 24, safe.right + side);
	self.grid.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
	[self.grid.collectionViewLayout invalidateLayout];
}

- (CGSize)collectionView:(UICollectionView *)p_grid layout:(UICollectionViewLayout *)p_layout sizeForItemAtIndexPath:(NSIndexPath *)p_at {
	CGFloat room = p_grid.bounds.size.width - p_grid.contentInset.left - p_grid.contentInset.right;
	int across = MAX(2, (int)((room + 14) / 244));
	CGFloat w = floor((room - 14 * (across - 1)) / across);
	return CGSizeMake(w, floor(w * 0.66) + 64);
}

- (NSInteger)collectionView:(UICollectionView *)p_grid numberOfItemsInSection:(NSInteger)p_section {
	return (NSInteger)self.list.count + 1 + TEMPLATES;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)p_grid cellForItemAtIndexPath:(NSIndexPath *)p_at {
	GoPadCard *card = [p_grid dequeueReusableCellWithReuseIdentifier:@"card" forIndexPath:p_at];
	UIImageSymbolConfiguration *big = [UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightLight];
	card.isAccessibilityElement = NO;
	if (p_at.item == 0) {
		card.name.text = @"New project";
		card.when.text = @"";
		card.more.hidden = YES;
		card.picture.image = [UIImage systemImageNamed:@"plus" withConfiguration:big];
		card.picture.tintColor = ACCENT;
		card.picture.contentMode = UIViewContentModeCenter;
		return card;
	}
	if (p_at.item <= TEMPLATES) {
		int kind = (int)p_at.item - 1;
		UIImage *look = kind_picture(kind);
		card.name.text = KINDS[kind];
		card.when.text = @"Template";
		card.more.hidden = YES;
		card.picture.image = look ?: [UIImage systemImageNamed:@"cube" withConfiguration:big];
		card.picture.tintColor = SUB;
		card.picture.contentMode = look ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
		return card;
	}
	NSString *path = self.list[p_at.item - 1 - TEMPLATES];
	card.name.text = name_of(path);
	card.when.text = days_ago(when_opened(path));
	UIImage *seen = [UIImage imageWithContentsOfFile:[path stringByAppendingPathComponent:@".godot/gopad.png"]];
	card.picture.image = seen ?: [UIImage systemImageNamed:@"cube" withConfiguration:big];
	card.picture.tintColor = SUB;
	card.picture.contentMode = seen ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
	card.more.hidden = NO;
	__weak GoPadRoot *me = self;
	UIAction *rename = [UIAction actionWithTitle:@"Rename" image:[UIImage systemImageNamed:@"pencil"] identifier:nil handler:^(UIAction *a) {
		[me ask:@"Rename project" text:name_of(path) go:@"Rename" then:^(NSString *name) {
			set_name(path, name);
			[me look];
		}];
	}];
	UIAction *copy = [UIAction actionWithTitle:@"Make a copy" image:[UIImage systemImageNamed:@"plus.square.on.square"] identifier:nil handler:^(UIAction *a) {
		[me ask:@"Copy project" text:[name_of(path) stringByAppendingString:@" copy"] go:@"Make a copy" then:^(NSString *name) {
			[me busy:@"Copying" work:^id { return copy_project(path, name); } then:^(id to) {
				[me look];
				if (!to) {
					[me say:@"Couldn't copy it" more:@"There may not be enough room left on this device."];
				}
			}];
		}];
	}];
	UIAction *drop = [UIAction actionWithTitle:@"Delete" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *a) {
		[me drop:path];
	}];
	drop.attributes = UIMenuElementAttributesDestructive;
	card.more.menu = [UIMenu menuWithTitle:@"" children:@[ rename, copy, drop ]];
	return card;
}

- (void)collectionView:(UICollectionView *)p_grid didSelectItemAtIndexPath:(NSIndexPath *)p_at {
	[p_grid deselectItemAtIndexPath:p_at animated:YES];
	if (p_at.item == 0) {
		[self make];
		return;
	}
	if (p_at.item <= TEMPLATES) {
		[self make:KINDS[p_at.item - 1]];
		return;
	}
	NSString *path = self.list[p_at.item - 1 - TEMPLATES];
	NSString *why = trouble(path);
	if (why) {
		[self say:@"GoPad Engine can't open this project" more:why];
	} else if (has_gopad(path)) {
		[self open:path];
	} else {
		[self bring:path];
	}
}

- (void)make {
	GoPadKinds *c = [[GoPadKinds alloc] init];
	__weak GoPadRoot *me = self;
	c.then = ^(NSString *kind) {
		[me make:kind];
	};
	c.modalPresentationStyle = UIModalPresentationFormSheet;
	[self presentViewController:c animated:YES completion:nil];
}

- (void)make:(NSString *)p_kind {
	__weak GoPadRoot *me = self;
	[self ask:@"Name your project" text:@"" go:@"Make project" then:^(NSString *name) {
		[me busy:[@"Making " stringByAppendingString:name] work:^id { return make_project(p_kind, name); } then:^(id to) {
			if (to) {
				[me open:to];
			} else {
				[me say:@"Couldn't make it" more:@"There may not be enough room left on this device."];
			}
		}];
	}];
}

- (void)bring:(NSString *)p_path { // made elsewhere
	UIAlertController *c = [UIAlertController alertControllerWithTitle:[@"Open " stringByAppendingString:name_of(p_path)]
															   message:@"GoPad Engine adds its own folder, addons/gopad, to the project. One from an older Godot is also updated. A copy keeps the original as it is."
														preferredStyle:UIAlertControllerStyleAlert];
	__weak GoPadRoot *me = self;
	[c addAction:[UIAlertAction actionWithTitle:@"Open a copy" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
		[me busy:@"Copying" work:^id { return copy_project(p_path, [name_of(p_path) stringByAppendingString:@" copy"]); } then:^(id to) {
			if (to) {
				[me open:to];
			} else {
				[me say:@"Couldn't copy it" more:@"There may not be enough room left on this device."];
			}
		}];
	}]];
	[c addAction:[UIAlertAction actionWithTitle:@"Open the original" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [me open:p_path]; }]];
	[c addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
	[self presentViewController:c animated:YES completion:nil];
}

- (void)pick_zip {
	UIDocumentPickerViewController *page = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeZIP ] asCopy:YES];
	page.delegate = self;
	[self presentViewController:page animated:YES completion:nil];
}

- (void)unzip:(NSString *)p_zip {
	__weak GoPadRoot *me = self;
	[self busy:@"Unpacking" work:^id { return unzip_project(p_zip); } then:^(id got) {
		[me look];
		if ([got isKindOfClass:NSError.class]) {
			[me say:@"GoPad Engine can't open this project" more:[got localizedDescription]];
		} else {
			[me open:got];
		}
	}];
}

- (void)drop:(NSString *)p_path {
	UIAlertController *c = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete %@?", name_of(p_path)] message:@"The whole project goes, with everything in it. You can't get it back." preferredStyle:UIAlertControllerStyleAlert];
	__weak GoPadRoot *me = self;
	[c addAction:[UIAlertAction actionWithTitle:@"Keep" style:UIAlertActionStyleCancel handler:nil]];
	[c addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
		BOOL good = [files() removeItemAtPath:p_path error:nil];
		[me look];
		if (!good) {
			[me say:@"Couldn't delete it" more:@"Try again, or delete it in the Files app."];
		}
	}]];
	[self presentViewController:c animated:YES completion:nil];
}

- (void)ask:(NSString *)p_title text:(NSString *)p_text go:(NSString *)p_go then:(void (^)(NSString *))p_then {
	UIAlertController *c = [UIAlertController alertControllerWithTitle:p_title message:nil preferredStyle:UIAlertControllerStyleAlert];
	[c addTextFieldWithConfigurationHandler:^(UITextField *f) {
		f.text = p_text;
		f.placeholder = @"My game";
		f.autocapitalizationType = UITextAutocapitalizationTypeSentences;
		f.clearButtonMode = UITextFieldViewModeWhileEditing;
	}];
	[c addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
	__weak UIAlertController *box = c;
	UIAlertAction *go = [UIAlertAction actionWithTitle:p_go style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
		NSString *name = [box.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
		p_then(name.length > 0 ? name : @"My game");
	}];
	[c addAction:go];
	c.preferredAction = go;
	[self presentViewController:c animated:YES completion:nil];
}

- (void)say:(NSString *)p_title more:(NSString *)p_more {
	UIAlertController *c = [UIAlertController alertControllerWithTitle:p_title message:p_more preferredStyle:UIAlertControllerStyleAlert];
	[c addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
	[self presentViewController:c animated:YES completion:nil];
}

- (void)busy:(NSString *)p_title work:(id (^)(void))p_work then:(void (^)(id))p_then {
	GoPadLoading *over = [[GoPadLoading alloc] initWithFrame:self.view.bounds title:p_title];
	[self.view addSubview:over];
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		id out = p_work();
		dispatch_async(dispatch_get_main_queue(), ^{
			[over removeFromSuperview];
			p_then(out);
		});
	});
}

#pragma mark - Starting Godot

- (void)open:(NSString *)p_path {
	if (self.started) {
		return;
	}
	self.started = YES;
	GoPadLoading *over = [[GoPadLoading alloc] initWithFrame:self.view.bounds title:name_of(p_path)];
	[self.view addSubview:over];
	shown = over;
	dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
		BOOL good = prepare(p_path);
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{ // by now the loading screen is really there
			if (!good) {
				self.started = NO;
				[over removeFromSuperview];
				[self say:@"Couldn't open it" more:@"There may not be enough room left on this device."];
				return;
			}
			remember_opened(p_path);
			chosen = p_path;
			[self boot];
		});
	});
}

- (void)boot {
	unsetenv("GOPAD_READY");
	setenv("GOPAD_NEW", [in_app(@"new") fileSystemRepresentation], 1); // for New project inside GoPad
	gopad_progress = on_progress;
	gopad_boot();
	GDTViewController *godot = [[GDTViewController alloc] init];
	GDTAppDelegateService.viewController = godot;
	[self addChildViewController:godot];
	godot.view.frame = self.view.bounds;
	godot.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[self.view insertSubview:godot.view belowSubview:shown];
	[godot didMoveToParentViewController:self];
	[self.grid removeFromSuperview];
	[self.heading removeFromSuperview];
	[self.zip removeFromSuperview];
	dispatch_async(dispatch_get_main_queue(), ^{
		if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
			gopad_focus(); // iOS said so before Godot was there to hear it
		}
	});
	[NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(watch:) userInfo:nil repeats:YES];
}

#pragma mark - Pictures and other files from the device

// GoPad asks with GOPAD_PICK (see file_picker.gd): what|several|endings

static NSString *pick_folder() { // a fresh one each time
	NSString *to = [NSTemporaryDirectory() stringByAppendingPathComponent:[@"gopad-" stringByAppendingString:[[NSUUID UUID] UUIDString]]];
	[files() createDirectoryAtPath:to withIntermediateDirectories:YES attributes:nil error:nil];
	return to;
}

// A copy Godot can use, or nil. Godot can't read Apple's photo format or see how a camera was held, and a whole photo fills its memory.
static NSString *keep_copy(NSURL *p_from, NSString *p_folder, NSString *p_name) {
	NSString *ending = p_from.pathExtension.lowercaseString;
	NSString *name = [p_name stringByDeletingPathExtension];
	UIImage *image = [@[ @"jpg", @"jpeg", @"png", @"heic", @"heif", @"tif", @"tiff", @"gif", @"bmp" ] containsObject:ending] ? [UIImage imageWithContentsOfFile:p_from.path] : nil;
	NSString *to = [p_folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:ending.length ? ending : @"dat"]];
	if (image) {
		CGFloat w = image.size.width * image.scale, h = image.size.height * image.scale, most = MAX(w, h);
		BOOL plain = [@[ @"jpg", @"jpeg", @"png" ] containsObject:ending];
		if (!plain || most > 2048 || image.imageOrientation != UIImageOrientationUp) {
			CGFloat by = MIN(1.0, 2048.0 / MAX(most, 1.0));
			CGImageAlphaInfo alpha = CGImageGetAlphaInfo(image.CGImage);
			BOOL solid = alpha == kCGImageAlphaNone || alpha == kCGImageAlphaNoneSkipFirst || alpha == kCGImageAlphaNoneSkipLast;
			UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
			format.scale = 1;
			format.opaque = solid;
			format.preferredRange = UIGraphicsImageRendererFormatRangeStandard;
			CGSize size = CGSizeMake(MAX(round(w * by), 1), MAX(round(h * by), 1));
			UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:size format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
				[image drawInRect:CGRectMake(0, 0, size.width, size.height)];
			}];
			NSData *data = solid ? UIImageJPEGRepresentation(drawn, 0.92) : UIImagePNGRepresentation(drawn);
			to = [p_folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:solid ? @"jpg" : @"png"]];
			return [data writeToFile:to atomically:YES] ? to : nil;
		}
	}
	return [files() copyItemAtPath:p_from.path toPath:to error:nil] ? to : nil;
}

static void picked(NSArray *p_paths) { // "-" is nothing chosen; "?" is something that couldn't be read
	setenv("GOPAD_PICKED", p_paths == nil ? "-" : p_paths.count ? [[p_paths componentsJoinedByString:@"\n"] UTF8String] : "?", 1);
}

- (void)pick:(NSString *)p_wish {
	NSArray<NSString *> *wish = [p_wish componentsSeparatedByString:@"|"];
	if (wish.count < 3) {
		picked(nil);
		return;
	}
	BOOL many = [wish[1] intValue] != 0;
	UIViewController *page = nil;
	if ([wish[0] isEqualToString:@"photos"]) {
		PHPickerConfiguration *setup = [[PHPickerConfiguration alloc] init]; // this page needs no permission: GoPad only gets what you choose
		setup.filter = [PHPickerFilter imagesFilter];
		setup.selectionLimit = many ? 0 : 1;
		setup.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCompatible;
		if (many) {
			setup.selection = PHPickerConfigurationSelectionOrdered;
		}
		PHPickerViewController *photos = [[PHPickerViewController alloc] initWithConfiguration:setup];
		photos.delegate = self;
		page = photos;
	} else {
		NSMutableArray<UTType *> *types = [NSMutableArray array];
		if ([wish[0] isEqualToString:@"pictures"]) {
			[types addObject:UTTypeImage];
		} else {
			for (NSString *ending in [wish[2] componentsSeparatedByString:@","]) {
				UTType *type = [UTType typeWithFilenameExtension:ending];
				if (type && !type.dynamic) {
					[types addObject:type];
				} else { // iOS doesn't know this kind, so let everything be chosen
					[types addObject:UTTypeData];
				}
			}
		}
		UIDocumentPickerViewController *documents = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
		documents.allowsMultipleSelection = many;
		documents.delegate = self;
		page = documents;
	}
	page.presentationController.delegate = self;
	[self presentViewController:page animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)p_page didFinishPicking:(NSArray<PHPickerResult *> *)p_results {
	[p_page dismissViewControllerAnimated:YES completion:nil];
	if (p_results.count == 0) {
		picked(nil);
		return;
	}
	NSString *folder = pick_folder();
	NSMutableDictionary<NSNumber *, NSString *> *got = [NSMutableDictionary dictionary];
	dispatch_group_t all = dispatch_group_create();
	for (NSUInteger i = 0; i < p_results.count; i++) {
		NSItemProvider *item = p_results[i].itemProvider;
		NSString *name = [NSString stringWithFormat:@"%lu/%@", (unsigned long)i, item.suggestedName.length ? [item.suggestedName stringByReplacingOccurrencesOfString:@"/" withString:@"-"] : @"picture"];
		[files() createDirectoryAtPath:[folder stringByAppendingPathComponent:[name stringByDeletingLastPathComponent]] withIntermediateDirectories:YES attributes:nil error:nil];
		dispatch_group_enter(all);
		[item loadFileRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSURL *url, NSError *error) {
			NSString *copy = url ? keep_copy(url, folder, [name stringByAppendingString:@".x"]) : nil; // the file is gone after this
			if (copy) {
				@synchronized(got) {
					got[@(i)] = copy;
				}
			} else {
				NSLog(@"GoPad: couldn't read a photo: %@", error);
			}
			dispatch_group_leave(all);
		}];
	}
	dispatch_group_notify(all, dispatch_get_main_queue(), ^{
		NSMutableArray<NSString *> *paths = [NSMutableArray array];
		for (NSUInteger i = 0; i < p_results.count; i++) {
			if (got[@(i)]) {
				[paths addObject:got[@(i)]];
			}
		}
		picked(paths);
	});
}

- (void)documentPicker:(UIDocumentPickerViewController *)p_page didPickDocumentsAtURLs:(NSArray<NSURL *> *)p_urls {
	if (!self.started) { // Open a ZIP, on the first screen
		if (p_urls.count > 0) {
			[self unzip:p_urls[0].path];
		}
		return;
	}
	NSMutableArray<NSString *> *paths = [NSMutableArray array];
	for (NSURL *url in p_urls) {
		NSString *copy = keep_copy(url, pick_folder(), url.lastPathComponent);
		if (copy) {
			[paths addObject:copy];
		}
	}
	picked(paths);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)p_page {
	picked(nil);
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)p_page { // pulled down
	picked(nil);
}

// GoPad asks with GOPAD_SHARE (see file_share.gd): action|file. Apple's page both shares and saves.
- (void)share:(NSString *)p_wish {
	NSRange bar = [p_wish rangeOfString:@"|"];
	NSString *path = bar.location == NSNotFound ? @"" : [p_wish substringFromIndex:NSMaxRange(bar)];
	if (![files() fileExistsAtPath:path]) {
		setenv("GOPAD_SHARED", "failed", 1);
		return;
	}
	UIActivityViewController *page = [[UIActivityViewController alloc] initWithActivityItems:@[ [NSURL fileURLWithPath:path] ] applicationActivities:nil];
	page.completionWithItemsHandler = ^(UIActivityType type, BOOL done, NSArray *items, NSError *error) {
		setenv("GOPAD_SHARED", error ? "failed" : done ? "done" : "cancelled", 1);
	};
	page.popoverPresentationController.sourceView = self.view; // an iPad needs to know where to put it
	page.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
	page.popoverPresentationController.permittedArrowDirections = 0;
	[self presentViewController:page animated:YES completion:nil];
}

- (void)watch:(NSTimer *)p_timer {
	const char *send = getenv("GOPAD_SHARE");
	if (send && *send) {
		NSString *text = [NSString stringWithUTF8String:send];
		unsetenv("GOPAD_SHARE");
		[self share:text];
	}
	const char *wish = getenv("GOPAD_PICK");
	if (wish && *wish) {
		NSString *text = [NSString stringWithUTF8String:wish];
		unsetenv("GOPAD_PICK");
		[self pick:text];
	}
	if (getenv("GOPAD_CLOSE")) { // another project was picked: the next start opens it
		exit(0);
	}
	if (!shown) {
		return;
	}
	self.waited++;
	if (getenv("GOPAD_READY") || self.waited > 240) { // a minute of Godot running without a word from GoPad: show what there is
		GoPadLoading *over = shown;
		shown = nil;
		gopad_progress = nullptr;
		[UIView animateWithDuration:0.25 animations:^{ over.alpha = 0; } completion:^(BOOL done) { [over removeFromSuperview]; }];
	}
}

@end

UIViewController *gopad_first_screen(void) {
	return [[GoPadRoot alloc] init];
}

int gopad_start(int p_argc, char **r_args, int p_max) {
	NSMutableArray<NSString *> *args = [@[ @"--editor", @"--path", chosen, @"--log-file", [docs() stringByAppendingPathComponent:@"logs/gopad.log"] ] mutableCopy];
#if TARGET_OS_SIMULATOR
	[args addObjectsFromArray:@[ @"--rendering-method", @"gl_compatibility" ]]; // Godot can't use Metal there
#endif
	if (extra.count > 0) {
		[args addObject:@"--"];
		[args addObjectsFromArray:extra];
	}
	p_argc = 1; // only the program's own name: the rest was for GoPad
	for (NSString *arg in args) {
		if (p_argc < p_max - 1) {
			r_args[p_argc++] = strdup([arg UTF8String]);
		}
	}
	r_args[p_argc] = nullptr;
	return p_argc;
}

#endif // TOOLS_ENABLED
