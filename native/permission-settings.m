// permission-settings — 授权分级设置窗口：案头 PM 代管时的规则
//
// 用法:
//   permission-settings [--settings <settings.json>] [--host-rules <host-rules.json>] [--icon <icns>] [--print]
//
// 两层规则（2026-11-27 定）。你直接用编程代理时，只照它自己的规则；这个窗口不改那一层。
// 六行，每行：
//   左边  类名与一句话说明；
//   中间  编程代理自己对这一类的规则（只读，读自插件写的 host-rules.json：放行 / 询问 / 拒绝 / 视请求而定）；
//   右边  案头 PM 代管时：同编程代理 / 人工 / 案头 pm / 静默。只对案头交办（Docket 打开的会话）生效。
// 点选即写回 settings.json 的 permissionClasses（原子替换；选「同编程代理」就删掉这一类），插件每次判定都会重读。
// 界面中英双语：settings.json 的 uiLanguage（"zh" / "en"）优先，没有就跟随系统首选语言；右下角可切换。
// 同一时间只开一个窗口：再开时把已开的那个叫到前面，自己退出。
// --print：不开窗口，把当前六行的状态打印成 JSON（用于验收与排查）。

#import <Cocoa/Cocoa.h>
#include <fcntl.h>
#include <sys/file.h>

static NSString *gSettingsPath;
static NSString *gHostRulesPath;
/** 当前界面语言："zh" 或 "en"。只管显示；--print 的字段不随它变 */
static NSString *gLang;

/** 右列的四个选项；follow 表示不设，同编程代理 */
static NSArray<NSString *> *kChoices;
static NSArray<NSString *> *kTiers;
static NSArray<NSString *> *kClasses;
static NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *kStrings;

static void initTables(void) {
    kChoices = @[ @"follow", @"human", @"pm", @"silent" ];
    kTiers = @[ @"human", @"pm", @"silent" ];
    kClasses = @[ @"1", @"2", @"3", @"4", @"5", @"6" ];
    // 界面文案：加一条文案就在这里两种语言各加一行，用 T(@"键") 取
    kStrings = @{
        @"zh" : @{
            @"window.title" : @"授权分级：案头 PM 代管时",
            @"header.class" : @"类",
            @"header.host" : @"编程代理自己的规则",
            @"header.pm" : @"案头 PM 代管时",
            @"class.format" : @"类 %@ · %@",
            @"class1.name" : @"不可逆或越界",
            @"class1.desc" : @"删除、sudo、凭证与密钥、对外发布、项目外写入、判不清归属",
            @"class2.name" : @"项目外只读",
            @"class2.desc" : @"读取、搜索项目目录以外的文件",
            @"class3.name" : @"项目内执行",
            @"class3.desc" : @"在项目里跑 shell 命令",
            @"class4.name" : @"项目内写入",
            @"class4.desc" : @"在项目里编辑、写入、新建文件",
            @"class5.name" : @"项目内只读",
            @"class5.desc" : @"读取、搜索项目里的文件",
            @"class6.name" : @"无副作用",
            @"class6.desc" : @"查询、列目录、读配置、联网检索",
            @"choice.follow" : @"同编程代理",
            @"choice.human" : @"问我",
            @"choice.pm" : @"交给 PM",
            @"choice.silent" : @"放行",
            @"radio.a11y" : @"类 %@ 案头 PM 代管时：%@",
            @"host.allow" : @"放行",
            @"host.ask" : @"询问",
            @"host.deny" : @"拒绝",
            @"host.mixed" : @"视请求而定",
            @"host.default" : @"（默认）",
            @"host.unknown" : @"尚未读到",
            @"host.unknown.tip" : @"OpenCode 加载 permission-notify 后会写出这一列",
            @"language.system" : @"跟随系统",
            @"language.a11y" : @"界面语言",
            @"status.idle" : @"你直接用编程代理时，只照中间这一列，这里的选择不影响它。右侧只改案头 PM 代你和编程代理交互时的规则：「交给 PM」时，类 2–4 先放行、PM 核实时复核，类 1 先请 PM 判断，拿不准再问你。编程代理的拒绝规则始终生效。设置文件：%@",
            @"status.saved" : @"已保存：案头 PM 代管时，类 %@ → %@",
            @"status.failed" : @"保存失败：%@",
        },
        @"en" : @{
            @"window.title" : @"Permission classes: when Docket's PM manages a handoff",
            @"header.class" : @"Class",
            @"header.host" : @"The coding agent's own rule",
            @"header.pm" : @"When Docket's PM manages it",
            @"class.format" : @"Class %@ · %@",
            @"class1.name" : @"Irreversible or out of bounds",
            @"class1.desc" : @"Deletes, sudo, credentials and keys, publishing, writes outside the project, unclear ownership",
            @"class2.name" : @"Read outside the project",
            @"class2.desc" : @"Read and search files outside the project directory",
            @"class3.name" : @"Run in the project",
            @"class3.desc" : @"Run shell commands in the project",
            @"class4.name" : @"Write in the project",
            @"class4.desc" : @"Edit, write and create files in the project",
            @"class5.name" : @"Read in the project",
            @"class5.desc" : @"Read and search files in the project",
            @"class6.name" : @"No side effects",
            @"class6.desc" : @"Queries, directory listings, reading config, web search",
            @"choice.follow" : @"Same as the agent",
            @"choice.human" : @"Ask me",
            @"choice.pm" : @"The PM",
            @"choice.silent" : @"Allow",
            @"radio.a11y" : @"Class %@ when Docket's PM manages it: %@",
            @"host.allow" : @"Allow",
            @"host.ask" : @"Ask",
            @"host.deny" : @"Deny",
            @"host.mixed" : @"Depends on the request",
            @"host.default" : @" (default)",
            @"host.unknown" : @"Not read yet",
            @"host.unknown.tip" : @"Written once OpenCode loads permission-notify",
            @"language.system" : @"System",
            @"language.a11y" : @"Interface language",
            @"status.idle" : @"When you use the coding agent yourself, only its own rule (middle) applies; nothing here changes it. The right column sets the rules for Docket's PM working with the coding agent for you. With The PM, classes 2 to 4 are allowed and reviewed when the PM checks the run, and class 1 waits for the PM, which asks you when unsure. The agent's deny rules always apply. Settings file: %@",
            @"status.saved" : @"Saved: when Docket's PM manages it, class %@ → %@",
            @"status.failed" : @"Save failed: %@",
        },
    };
}

static NSString *TL(NSString *lang, NSString *key) {
    return kStrings[lang][key] ?: kStrings[@"en"][key] ?: key;
}

static NSString *T(NSString *key) {
    return TL(gLang, key);
}

static NSString *argValue(NSArray<NSString *> *args, NSString *flag) {
    NSUInteger i = [args indexOfObject:flag];
    if (i == NSNotFound || i + 1 >= args.count) return nil;
    return args[i + 1];
}

// ---------- 文件 ----------

static NSMutableDictionary *readJSON(NSString *path) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return [NSMutableDictionary dictionary];
    id obj = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil];
    return [obj isKindOfClass:[NSMutableDictionary class]] ? obj : [NSMutableDictionary dictionary];
}

static NSMutableDictionary *readSettings(void) {
    return readJSON(gSettingsPath);
}

/** 案头 PM 代管时的选择：permissionClasses 里显式设过的类 */
static NSDictionary *userClasses(void) {
    id raw = readSettings()[@"permissionClasses"];
    if (![raw isKindOfClass:[NSDictionary class]]) return @{};
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *key in raw) {
        id value = raw[key];
        if ([value isKindOfClass:[NSString class]] && [kTiers containsObject:value]) out[key] = value;
    }
    return out;
}

/** 编程代理自己的规则，按类：{"1": {"effect": "allow|ask|deny|mixed", "defaulted": bool, "rules": [...]}, ...} */
static NSDictionary *hostClasses(void) {
    id classes = readJSON(gHostRulesPath)[@"classes"];
    return [classes isKindOfClass:[NSDictionary class]] ? classes : @{};
}

/** 改设置文件里的某些键，保留其他键；写临时文件再改名，插件不会读到半截 */
static BOOL writeSettings(void (^mutate)(NSMutableDictionary *settings)) {
    NSMutableDictionary *settings = readSettings();
    mutate(settings);
    NSData *data = [NSJSONSerialization dataWithJSONObject:settings
                                                   options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                                     error:nil];
    if (!data) return NO;
    [[NSFileManager defaultManager] createDirectoryAtPath:[gSettingsPath stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    NSString *tmp = [gSettingsPath stringByAppendingString:@".tmp"];
    if (![data writeToFile:tmp atomically:NO]) return NO;
    return rename(tmp.fileSystemRepresentation, gSettingsPath.fileSystemRepresentation) == 0;
}

/** 只改 permissionClasses 的一类；tier 为 nil 表示同编程代理，删掉这一类 */
static BOOL writeClass(NSString *cls, NSString *tier) {
    return writeSettings(^(NSMutableDictionary *settings) {
        NSMutableDictionary *classes = [settings[@"permissionClasses"] isKindOfClass:[NSDictionary class]]
                                           ? [settings[@"permissionClasses"] mutableCopy]
                                           : [NSMutableDictionary dictionary];
        if (tier) classes[cls] = tier;
        else [classes removeObjectForKey:cls];
        settings[@"permissionClasses"] = classes;
    });
}

// ---------- 语言：settings.json 的 uiLanguage（"zh" / "en"）优先，缺省或不合法时跟随系统首选语言 ----------

static NSString *systemLanguage(void) {
    NSString *first = NSLocale.preferredLanguages.firstObject ?: @"en";
    return [first hasPrefix:@"zh"] ? @"zh" : @"en";
}

static NSString *savedLanguage(void) {
    id value = readSettings()[@"uiLanguage"];
    return [value isEqual:@"zh"] || [value isEqual:@"en"] ? value : nil;
}

/** lang 为 nil 表示删掉 uiLanguage，回到跟随系统 */
static BOOL writeLanguage(NSString *lang) {
    return writeSettings(^(NSMutableDictionary *settings) {
        if (lang) settings[@"uiLanguage"] = lang;
        else [settings removeObjectForKey:@"uiLanguage"];
    });
}

// ---------- 状态 ----------

/** 中间列的文字与悬停说明 */
static NSArray<NSString *> *hostText(NSString *lang, NSDictionary *host) {
    NSString *effect = [host[@"effect"] isKindOfClass:[NSString class]] ? host[@"effect"] : nil;
    if (!effect) return @[ TL(lang, @"host.unknown"), TL(lang, @"host.unknown.tip") ];
    NSString *text = TL(lang, [@"host." stringByAppendingString:effect]);
    if ([host[@"defaulted"] boolValue] && ![effect isEqual:@"mixed"]) text = [text stringByAppendingString:TL(lang, @"host.default")];
    NSArray *rules = [host[@"rules"] isKindOfClass:[NSArray class]] ? host[@"rules"] : @[];
    return @[ text, rules.count ? [rules componentsJoinedByString:@"\n"] : text ];
}

/** 一行的状态。host / host_label 固定中文给 --print；ui_ 开头的是当前界面语言的版本 */
static NSDictionary *rowState(NSString *cls, NSDictionary *user, NSDictionary *hosts) {
    NSDictionary *host = [hosts[cls] isKindOfClass:[NSDictionary class]] ? hosts[cls] : @{};
    NSArray *fixed = hostText(@"zh", host), *shown = hostText(gLang, host);
    return @{
        @"class" : cls,
        @"pm" : user[cls] ?: @"follow",
        @"host" : host[@"effect"] ?: @"unknown",
        @"host_label" : fixed[0],
        @"ui_host_label" : shown[0],
        @"ui_host_detail" : shown[1],
    };
}

static NSArray<NSDictionary *> *allStates(void) {
    NSDictionary *user = userClasses(), *hosts = hostClasses();
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *cls in kClasses) [out addObject:rowState(cls, user, hosts)];
    return out;
}

// ---------- 窗口 ----------

@interface Row : NSObject
@property(nonatomic, copy) NSString *cls;
@property(nonatomic, strong) NSTextField *host;
@property(nonatomic, strong) NSArray<NSButton *> *radios;
@end

@implementation Row
@end

@interface Controller : NSObject <NSWindowDelegate>
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) NSMutableArray<Row *> *rows;
@property(nonatomic, strong) NSTextField *status;
/** 刚保存或保存失败的提示；为 nil 时状态栏显示常驻说明 */
@property(nonatomic, copy) NSString *notice;
@end

static NSTextField *label(NSString *text, CGFloat size, BOOL bold, NSColor *color) {
    NSTextField *field = [NSTextField labelWithString:text];
    field.font = bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size];
    field.textColor = color;
    field.lineBreakMode = NSLineBreakByTruncatingTail;
    return field;
}

/**
 * 设文字并标上界面语言。首选语言里繁体排在简体前面时（如 en-US、zh-Hant-HK、zh-Hans），
 * 不标语言的中文会按繁体习惯把「、。」画在字格正中。先设好 font、textColor、lineBreakMode 再调。
 */
static void setText(NSTextField *field, NSString *text) {
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.lineBreakMode = field.lineBreakMode;
    field.attributedStringValue = [[NSAttributedString alloc] initWithString:text ?: @""
                                                                  attributes:@{
                                                                      NSFontAttributeName : field.font,
                                                                      NSForegroundColorAttributeName : field.textColor,
                                                                      NSParagraphStyleAttributeName : paragraph,
                                                                      (NSString *)kCTLanguageAttributeName : [gLang isEqual:@"zh"] ? @"zh-Hans" : @"en"
                                                                  }];
}

static CGFloat textWidth(NSString *text, NSFont *font) {
    return ceil([text sizeWithAttributes:@{NSFontAttributeName : font}].width);
}

static CGFloat textHeight(NSString *text, NSFont *font, CGFloat width) {
    return ceil([text boundingRectWithSize:NSMakeSize(width, 1000)
                                   options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName : font}]
                    .size.height);
}

@implementation Controller

/** 按当前语言量好每一列再排版；切换语言时整窗重排 */
- (void)build {
    NSView *content = self.window.contentView;
    for (NSView *view in [content.subviews copy]) [view removeFromSuperview];
    self.window.title = T(@"window.title");

    NSFont *nameFont = [NSFont boldSystemFontOfSize:13], *small = [NSFont systemFontOfSize:11], *head = [NSFont boldSystemFontOfSize:12];
    const CGFloat margin = 20, gap = 24;

    // 第一列：类名不换行；说明按列宽折行，最多两行
    CGFloat nameWidth = 0, descWidth = 0;
    for (NSString *cid in kClasses) {
        NSString *name = [NSString stringWithFormat:T(@"class.format"), cid, T([NSString stringWithFormat:@"class%@.name", cid])];
        nameWidth = MAX(nameWidth, textWidth(name, nameFont));
        descWidth = MAX(descWidth, textWidth(T([NSString stringWithFormat:@"class%@.desc", cid]), small));
    }
    CGFloat col1 = MAX(nameWidth, MIN(descWidth, 360)) + 4;
    CGFloat descHeight = 0;
    for (NSString *cid in kClasses) {
        descHeight = MAX(descHeight, textHeight(T([NSString stringWithFormat:@"class%@.desc", cid]), small, col1));
    }
    CGFloat rowHeight = MAX(58, 10 + 18 + 4 + descHeight + 10);

    // 第二列：编程代理自己的规则，按最长的一种量
    CGFloat col2 = textWidth(T(@"header.host"), head);
    for (NSString *key in @[ @"host.allow", @"host.ask", @"host.deny", @"host.mixed", @"host.unknown" ]) {
        col2 = MAX(col2, textWidth([T(key) stringByAppendingString:T(@"host.default")], [NSFont systemFontOfSize:12]));
    }
    col2 += 8;

    // 第三列：四个单选按各自宽度依次排开，间距一致
    const CGFloat radioGap = 16;
    NSMutableArray<NSNumber *> *radioX = [NSMutableArray array], *radioW = [NSMutableArray array];
    CGFloat col3 = 0;
    for (NSString *choice in kChoices) {
        NSButton *probe = [NSButton radioButtonWithTitle:T([@"choice." stringByAppendingString:choice]) target:nil action:nil];
        [probe sizeToFit];
        if (col3 > 0) col3 += radioGap;
        [radioX addObject:@(col3)];
        [radioW addObject:@(probe.frame.size.width + 4)];
        col3 += probe.frame.size.width + 4;
    }
    col3 = MAX(col3, textWidth(T(@"header.pm"), head));

    CGFloat x1 = margin, x2 = x1 + col1 + gap, x3 = x2 + col2 + gap;
    CGFloat width = x3 + col3 + margin;

    // 底栏：左边状态说明（最多四行），右边语言切换
    NSSegmentedControl *language = [NSSegmentedControl segmentedControlWithLabels:@[ T(@"language.system"), @"中文", @"English" ]
                                                                     trackingMode:NSSegmentSwitchTrackingSelectOne
                                                                           target:self
                                                                           action:@selector(languagePicked:)];
    language.controlSize = NSControlSizeSmall;
    language.font = small;
    [language sizeToFit];
    language.identifier = @"language";
    [language setAccessibilityLabel:T(@"language.a11y")];
    NSString *saved = savedLanguage();
    language.selectedSegment = saved == nil ? 0 : [saved isEqual:@"zh"] ? 1 : 2;
    CGFloat statusWidth = width - margin * 2 - language.frame.size.width - gap;
    CGFloat statusHeight = MIN(textHeight([NSString stringWithFormat:T(@"status.idle"), gSettingsPath], small, statusWidth), 4 * 15);
    CGFloat bottom = MAX(64, statusHeight + 32);

    CGFloat top = 64, height = top + rowHeight * kClasses.count + bottom;
    NSRect frame = self.window.frame;
    NSRect next = [self.window frameRectForContentRect:NSMakeRect(0, 0, width, height)];
    next.origin = NSMakePoint(frame.origin.x, NSMaxY(frame) - next.size.height);   // 左上角不动
    [self.window setFrame:next display:YES];

    NSArray *headers = @[ @[ T(@"header.class"), @(x1), @(col1) ], @[ T(@"header.host"), @(x2), @(col2) ], @[ T(@"header.pm"), @(x3), @(col3) ] ];
    for (NSArray *h in headers) {
        NSTextField *field = label(@"", 12, YES, NSColor.secondaryLabelColor);
        setText(field, h[0]);
        field.frame = NSMakeRect([h[1] doubleValue], height - 36, [h[2] doubleValue], 18);
        [content addSubview:field];
    }

    self.rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < kClasses.count; i++) {
        NSString *cid = kClasses[i];
        CGFloat y = height - top - rowHeight * (i + 1);
        CGFloat mid = y + rowHeight / 2;

        NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(margin, y + rowHeight - 1, width - margin * 2, 1)];
        line.boxType = NSBoxSeparator;
        [content addSubview:line];

        NSString *nameText = [NSString stringWithFormat:T(@"class.format"), cid, T([NSString stringWithFormat:@"class%@.name", cid])];
        NSTextField *name = label(@"", 13, YES, NSColor.labelColor);
        setText(name, nameText);
        name.frame = NSMakeRect(x1, y + rowHeight - 10 - 18, col1, 18);
        NSString *descText = T([NSString stringWithFormat:@"class%@.desc", cid]);
        NSTextField *desc = [NSTextField wrappingLabelWithString:@""];
        desc.font = small;
        desc.textColor = NSColor.secondaryLabelColor;
        desc.maximumNumberOfLines = 2;
        setText(desc, descText);
        desc.frame = NSMakeRect(x1, y + rowHeight - 10 - 18 - 4 - descHeight, col1, descHeight);
        desc.toolTip = descText;
        [content addSubview:name];
        [content addSubview:desc];

        NSTextField *host = label(@"", 12, NO, NSColor.labelColor);
        host.frame = NSMakeRect(x2, mid - 9, col2, 18);
        [content addSubview:host];

        // 每行的四个单选放进同一个容器，系统按容器自动互斥
        NSView *group = [[NSView alloc] initWithFrame:NSMakeRect(x3, mid - 12, col3, 24)];
        NSMutableArray *radios = [NSMutableArray array];
        for (NSUInteger t = 0; t < kChoices.count; t++) {
            NSString *choiceLabel = T([@"choice." stringByAppendingString:kChoices[t]]);
            NSButton *radio = [NSButton radioButtonWithTitle:choiceLabel target:self action:@selector(picked:)];
            radio.frame = NSMakeRect(radioX[t].doubleValue, 0, radioW[t].doubleValue, 24);
            radio.tag = (NSInteger)(i * 10 + t);
            radio.identifier = [NSString stringWithFormat:@"class%@-%@", cid, kChoices[t]];
            [radio setAccessibilityLabel:[NSString stringWithFormat:T(@"radio.a11y"), cid, choiceLabel]];
            [group addSubview:radio];
            [radios addObject:radio];
        }
        [content addSubview:group];

        Row *row = [Row new];
        row.cls = cid;
        row.host = host;
        row.radios = radios;
        [self.rows addObject:row];
    }

    self.status = [NSTextField wrappingLabelWithString:@""];
    self.status.font = small;
    self.status.textColor = NSColor.tertiaryLabelColor;
    self.status.maximumNumberOfLines = 4;
    self.status.frame = NSMakeRect(margin, (bottom - statusHeight) / 2, statusWidth, statusHeight);
    [content addSubview:self.status];

    NSSize segment = language.frame.size;
    language.frame = NSMakeRect(width - margin - segment.width, (bottom - segment.height) / 2, segment.width, segment.height);
    [content addSubview:language];

    [self refresh];
}

- (void)refresh {
    NSArray *states = allStates();
    for (NSUInteger i = 0; i < self.rows.count; i++) {
        Row *row = self.rows[i];
        NSDictionary *state = states[i];
        NSUInteger selected = [kChoices indexOfObject:state[@"pm"]];
        for (NSUInteger t = 0; t < row.radios.count; t++) row.radios[t].state = t == selected ? NSControlStateValueOn : NSControlStateValueOff;
        row.host.textColor = [state[@"host"] isEqual:@"deny"] ? NSColor.systemRedColor
                             : [state[@"host"] isEqual:@"ask"] ? NSColor.systemOrangeColor
                             : [state[@"host"] isEqual:@"unknown"] ? NSColor.tertiaryLabelColor
                                                                    : NSColor.labelColor;
        setText(row.host, state[@"ui_host_label"]);
        row.host.toolTip = state[@"ui_host_detail"];
    }
    setText(self.status, self.notice ?: [NSString stringWithFormat:T(@"status.idle"), gSettingsPath]);
}

- (void)picked:(NSButton *)sender {
    NSUInteger i = (NSUInteger)sender.tag / 10, t = (NSUInteger)sender.tag % 10;
    NSString *cls = kClasses[i], *choice = kChoices[t];
    BOOL ok = writeClass(cls, [choice isEqual:@"follow"] ? nil : choice);
    self.notice = ok ? [NSString stringWithFormat:T(@"status.saved"), cls, T([@"choice." stringByAppendingString:choice])]
                     : [NSString stringWithFormat:T(@"status.failed"), gSettingsPath];
    [self refresh];
}

- (void)languagePicked:(NSSegmentedControl *)sender {
    NSString *lang = sender.selectedSegment == 1 ? @"zh" : sender.selectedSegment == 2 ? @"en" : nil;
    BOOL ok = writeLanguage(lang);
    gLang = lang ?: systemLanguage();
    self.notice = ok ? nil : [NSString stringWithFormat:T(@"status.failed"), gSettingsPath];
    [self build];
}

- (void)windowWillClose:(NSNotification *)notification {
    [NSApp terminate:nil];
}

@end

/** 同一时间只开一个窗口：锁住设置旁边的 settings-window.lock；锁已被占就把那个窗口叫到前面。返回是否该退出 */
static BOOL anotherWindowIsOpen(void) {
    NSString *path = [[gSettingsPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"settings-window.lock"];
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:nil];
    int fd = open(path.fileSystemRepresentation, O_RDWR | O_CREAT, 0644);
    if (fd < 0) return NO;  // 锁不了就照常开，不因为这一步挡住用户
    if (flock(fd, LOCK_EX | LOCK_NB) == 0) {
        ftruncate(fd, 0);
        dprintf(fd, "%d\n", getpid());
        return NO;  // fd 一直开着，进程退出时锁自动释放
    }
    char buffer[32] = {0};
    pread(fd, buffer, sizeof(buffer) - 1, 0);
    close(fd);
    pid_t other = (pid_t)atoi(buffer);
    NSRunningApplication *app = other > 0 ? [NSRunningApplication runningApplicationWithProcessIdentifier:other] : nil;
    [app activateWithOptions:NSApplicationActivateAllWindows];
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        initTables();
        NSArray<NSString *> *args = [[NSProcessInfo processInfo] arguments];
        NSString *base = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/opencode/permission-notify"];
        gSettingsPath = argValue(args, @"--settings") ?: [base stringByAppendingPathComponent:@"settings.json"];
        gHostRulesPath = argValue(args, @"--host-rules") ?: [[gSettingsPath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"host-rules.json"];
        gLang = savedLanguage() ?: systemLanguage();

        if ([args containsObject:@"--print"]) {
            NSData *data = [NSJSONSerialization dataWithJSONObject:allStates() options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:nil];
            printf("%s\n", [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding].UTF8String);
            return 0;
        }
        if (anotherWindowIsOpen()) return 0;

        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        // The app that opens the window may lend its icon for the Dock (Docket passes its own); else the default.
        NSString *icon = argValue(args, @"--icon");
        NSImage *image = icon ? [[NSImage alloc] initWithContentsOfFile:icon] : nil;
        if (image) NSApp.applicationIconImage = image;
        Controller *controller = [Controller new];
        controller.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 900, 500)
                                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
                                                          backing:NSBackingStoreBuffered
                                                            defer:NO];
        controller.window.delegate = controller;
        [controller.window center];
        [controller build];
        [controller.window center];
        [controller.window makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
        [NSTimer scheduledTimerWithTimeInterval:2.0 target:controller selector:@selector(refresh) userInfo:nil repeats:YES];
        [NSApp run];
    }
    return 0;
}
