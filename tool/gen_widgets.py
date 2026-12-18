"""Writes the My Day widget layouts and resources.

usage: python3 gen_widgets.py <android res dir>

Every layout uses the same view ids for the same thing (time, temp,
prayer_0..4, next_label, ...) so one renderer in MyDayWidgets.kt fills all
of them; a layout simply leaves out what it doesn't show.
"""
import os
import sys

RES = sys.argv[1]
NS = 'xmlns:android="http://schemas.android.com/apk/res/android"'


def write(path, text):
    full = os.path.join(RES, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, 'w') as f:
        f.write(text.strip() + '\n')


def attrs(**kw):
    out = []
    for k, v in kw.items():
        if v is None:
            continue
        k = k.replace('__', ':').replace('_', '_')
        out.append(f'{k}="{v}"')
    return out


def view(tag, ind, a, children=None):
    pad = ' ' * ind
    lines = [f'{pad}<{tag}']
    lines += [f'{pad}    {x}' for x in a]
    if children is None:
        lines[-1] += ' />'
        return '\n'.join(lines) + '\n'
    lines[-1] += '>'
    return '\n'.join(lines) + '\n' + ''.join(children) + f'{pad}</{tag}>\n'


def A(**kw):
    """android: attributes; keys like layout_width -> android:layout_width."""
    out = []
    for k, v in kw.items():
        if v is None:
            continue
        out.append(f'android:{k}="{v}"')
    return out


# The app's fonts (res/font), so the widgets look like the app rather than
# the phone's system font.
INTER = '@font/inter'
GROTESK = '@font/space_grotesk'


def text(ind, id=None, size=12, color='widget_fg', bold=False, w='wrap_content', h='wrap_content', **kw):
    a = A(id=f'@+id/{id}' if id else None, layout_width=w, layout_height=h)
    kw.setdefault('fontFamily', INTER)
    a += A(**{k: v for k, v in kw.items()})
    a += A(includeFontPadding='false', textColor=f'@color/{color}', textSize=f'{size}sp', maxLines='1')
    if bold:
        a += A(textStyle='bold')
    return view('TextView', ind, a)


def clock(ind, id, fmt, size, color='widget_fg', bold=True, font=None, **kw):
    a = A(id=f'@+id/{id}', layout_width='wrap_content', layout_height='wrap_content',
          format12Hour=fmt, format24Hour=fmt)
    a += A(**kw)
    a += A(fontFamily=font or INTER)
    a += A(includeFontPadding='false', textColor=f'@color/{color}', textSize=f'{size}sp', maxLines='1')
    if bold:
        a += A(textStyle='bold')
    return view('TextClock', ind, a)


def row(ind, children, w='match_parent', h='wrap_content', **kw):
    return view('LinearLayout', ind, A(layout_width=w, layout_height=h, orientation='horizontal', **kw), children)


def col(ind, children, w='wrap_content', h='wrap_content', **kw):
    return view('LinearLayout', ind, A(layout_width=w, layout_height=h, orientation='vertical', **kw), children)


def image(ind, id, src, size, **kw):
    a = A(id=f'@+id/{id}' if id else None, layout_width=f'{size}dp', layout_height=f'{size}dp', src=f'@drawable/{src}')
    a += A(**kw)
    a += A(importantForAccessibility='no')
    return view('ImageView', ind, a)


def time_block(ind, size, sec_size, fg='widget_fg', muted='widget_muted', top=None):
    """Big clock with optional seconds and AM/PM, baseline aligned."""
    return row(ind, [
        clock(ind + 4, 'time', 'h:mm', size, fg, font=GROTESK),
        clock(ind + 4, 'seconds', ':ss', sec_size, muted, font=GROTESK),
        text(ind + 4, 'ampm', 12, muted, bold=True, layout_marginStart='4dp'),  # set by the renderer: always AM/PM
    ], w='wrap_content', baselineAligned='true', layout_marginTop=top)


def temp_block(ind, size, fg='widget_fg', icon=22):
    return row(ind, [
        image(ind + 4, 'weather_icon', 'ic_w_cloud', icon),
        text(ind + 4, 'temp', size, fg, bold=True, layout_marginStart='5dp', fontFamily=GROTESK),
    ], w='wrap_content', gravity='center_vertical')


def place_line(ind, color='widget_muted', size=12):
    return row(ind, [
        image(ind + 4, None, 'ic_place', 11),
        text(ind + 4, 'place', size, color, layout_marginStart='3dp', maxWidth='170dp', ellipsize='end'),
    ], w='wrap_content', gravity='center_vertical')


def prayers(ind, name_size=11, time_size=15, top='8dp', pad='4dp', id='area_prayers'):
    cells = []
    for i in range(5):
        cells.append(col(ind + 4, [
            text(ind + 8, f'prayer_name_{i}', name_size, 'widget_muted'),
            text(ind + 8, f'prayer_time_{i}', time_size, 'widget_fg', bold=True, layout_marginTop='2dp'),
        ], w='0dp', id=f'@+id/prayer_{i}', layout_weight='1', layout_marginStart='2dp', layout_marginEnd='2dp',
            paddingTop=pad, paddingBottom=pad, gravity='center_horizontal'))
    return row(ind, cells, id=f'@+id/{id}' if id else None, layout_marginStart='-2dp', layout_marginEnd='-2dp',
               layout_marginTop=top)


def next_prayer(ind, size=12, timer_size=13, label_color='widget_muted', bold=False):
    """'Fajr at 7:42 AM', or 'Fajr in' + a live countdown in the last 30 minutes."""
    return row(ind, [
        text(ind + 4, 'next_label', size, label_color, bold=bold),
        view('Chronometer', ind + 4, A(id='@+id/next_timer', layout_width='wrap_content', layout_height='wrap_content',
                                       layout_marginStart='4dp', fontFamily=GROTESK,
                                       textColor='@color/widget_accent_text', textSize=f'{timer_size}sp',
                                       textStyle='bold', visibility='gone')),
    ], w='wrap_content', id='@+id/area_next', gravity='center_vertical')


def events_list(ind, header=True, chevron=False, top='6dp'):
    """Header bar, a line, then the scrolling list with its empty state.
    With [chevron] (Classic) the header ends in an arrow, as on the Home
    tab's Today card, and has no line under it."""
    parts = []
    if header:
        parts.append(row(ind + 4, [
            text(ind + 8, 'events_header', 11, 'widget_muted', bold=True, w='0dp', layout_weight='1',
                 letterSpacing='0.08', textAllCaps='true'),
            image(ind + 8, None, 'ic_chevron', 16) if chevron else next_prayer(ind + 8),
        ], gravity='center_vertical'))
        if not chevron:
            parts.append(view('FrameLayout', ind + 4, A(layout_width='match_parent', layout_height='1dp',
                                                        layout_marginTop='5dp', background='@color/widget_line')))
    parts.append(view('FrameLayout', ind + 4, A(layout_width='match_parent', layout_height='0dp', layout_weight='1'), [
        view('ListView', ind + 8, A(id='@+id/events_list', layout_width='match_parent', layout_height='match_parent',
                                    divider='@null', dividerHeight='0dp', fadingEdgeLength='12dp',
                                    requiresFadingEdge='vertical', scrollbarSize='2dp',
                                    scrollbarStyle='outsideOverlay')),
        row(ind + 8, [
            image(ind + 12, None, 'ic_event', 30, background='@drawable/widget_icon_bg', padding='6dp'),
            col(ind + 12, [
                text(ind + 16, 'empty_title', 14, 'widget_fg', bold=True, ellipsize='end'),
                text(ind + 16, 'empty_subtitle', 12, 'widget_muted', layout_marginTop='2dp', ellipsize='end'),
            ], w='0dp', layout_weight='1', layout_marginStart='12dp'),
        ], h='match_parent', id='@+id/events_empty', gravity='center_vertical', visibility='gone'),
    ]))
    return col(ind, parts, w='match_parent', h='0dp', id='@+id/area_events', layout_weight='1', layout_marginTop=top)


def root(children, bg='widget_bg', pad_h=16, pad_t=12, pad_b=10, gravity='center_vertical', comment=''):
    # The background is an ImageView under the content, so the renderer can
    # set its opacity (setImageAlpha) from the app's setting.
    bg_image = view('ImageView', 4, A(id='@+id/widget_bg', layout_width='match_parent', layout_height='match_parent',
                                      src=f'@drawable/{bg}', scaleType='fitXY', importantForAccessibility='no'))
    a = A(layout_width='match_parent', layout_height='match_parent', gravity=gravity, orientation='vertical',
          paddingStart=f'{pad_h}dp', paddingEnd=f'{pad_h}dp', paddingTop=f'{pad_t}dp', paddingBottom=f'{pad_b}dp')
    content = view('LinearLayout', 4, a, children)
    outer = A(id='@+id/widget_root', layout_width='match_parent', layout_height='match_parent')
    body = view('FrameLayout', 0, [NS] + outer, [bg_image, content])
    return f'<?xml version="1.0" encoding="utf-8"?>\n<!-- {comment} -->\n' + body


# ---------------------------------------------------------------- Classic
# One surface with the Home tab's three kinds of information, split by thin
# lines: time and date | weather; prayer times; today's events. The events
# take the height that is left and scroll; the renderer hides them on short
# widgets.
def section_line(ind):
    return view('FrameLayout', ind, A(layout_width='match_parent', layout_height='1dp', layout_marginTop='8dp',
                                      layout_marginBottom='8dp', background='@color/widget_classic_line'))


def classic_top(ind):
    """Classic's first section: time and date | weather."""
    return row(ind, [
        col(ind + 4, [
            time_block(ind + 8, 38, 18),
            clock(ind + 8, 'date', 'EEEE, d MMMM', 14, 'widget_fg', layout_marginTop='4dp'),
            text(ind + 8, 'hijri', 12, 'widget_muted', layout_marginTop='2dp', ellipsize='end', visibility='gone'),
        ], w='0dp', id='@+id/area_clock', layout_weight='1'),
        col(ind + 4, [
            temp_block(ind + 8, 26, icon=22),
            text(ind + 8, 'feels_long', 13, 'widget_fg', bold=True, layout_marginTop='3dp'),
            # Capped so a long condition never squeezes the clock.
            text(ind + 8, 'desc_hilo', 12, 'widget_muted', layout_marginTop='2dp', maxWidth='150dp', ellipsize='end'),
        ], id='@+id/area_weather', gravity='end', layout_marginStart='8dp'),
    ], gravity='center_vertical')


def classic_prayers(ind):
    """Classic's second section: "Prayer times", the next prayer, the five times."""
    return col(ind, [
        row(ind + 4, [
            text(ind + 8, None, 11, 'widget_muted', bold=True, w='0dp', layout_weight='1', letterSpacing='0.08',
                 textAllCaps='true', text='Prayer times'),
            next_prayer(ind + 8, 12, 13, 'widget_fg', bold=True),
        ], gravity='center_vertical'),
        prayers(ind + 4, top='5dp', id=None),
    ], w='match_parent', id='@+id/area_prayers')


def classic_events(ind):
    """Classic's third section: a line, then the week's events."""
    return [
        view('FrameLayout', ind, A(id='@+id/events_line', layout_width='match_parent', layout_height='1dp',
                                   layout_marginTop='8dp', background='@color/widget_classic_line')),
        events_list(ind, chevron=True, top='8dp'),
    ]


classic = root([
    classic_top(4),
    section_line(4),
    classic_prayers(4),
    *classic_events(4),
], bg='widget_bg_classic', pad_h=16, pad_t=14, pad_b=10,
   comment='Classic: time and weather, prayer times, and the week\'s events on one surface.')
write('layout/widget_main.xml', classic)

# ---------------------------------------------------------------- Classic, split in two
# Classic's first section on its own, and its other two together: the same
# views, sizes and spacing, so the pair looks like a Classic cut in half.
write('layout/widget_top.xml', root([classic_top(4)], bg='widget_bg_classic', pad_h=16, pad_t=14, pad_b=14,
                                    comment='Time & weather: Classic\'s first section.'))
write('layout/widget_plan.xml', root([classic_prayers(4), *classic_events(4)], bg='widget_bg_classic',
                                     pad_h=16, pad_t=14, pad_b=10, gravity='top',
                                     comment='Prayers & events: Classic\'s second and third sections.'))

# ---------------------------------------------------------------- Glance
# One slim band: time | date and next prayer | temperature.
glance = root([
    row(4, [
        col(8, [
            time_block(12, 26, 13),
            clock(12, 'date', 'EEE, d MMM', 12, 'widget_muted', bold=False, layout_marginTop='2dp'),
        ], id='@+id/area_clock'),
        view('FrameLayout', 8, A(layout_width='1dp', layout_height='32dp', layout_marginStart='10dp',
                                 layout_marginEnd='10dp', background='@color/widget_line')),
        col(8, [
            text(12, 'next_name', 14, 'widget_fg', bold=True),
            next_prayer(12, 12, 12),
        ], w='0dp', id='@+id/area_prayers', layout_weight='1'),
        col(8, [
            temp_block(12, 22, icon=18),
            text(12, 'feels_short', 11, 'widget_muted', layout_marginTop='4dp'),
        ], id='@+id/area_weather', gravity='end', layout_marginStart='6dp'),
    ], gravity='center_vertical'),
], bg='widget_bg_glass', pad_h=16, pad_t=8, pad_b=8, comment='Glance: one slim band for a 4x1 space.')
write('layout/widget_glance.xml', glance)

# ---------------------------------------------------------------- Prayer
# The next prayer large, how far through the current prayer time we are,
# then all five prayers.
prayer = root([
    row(4, [
        col(8, [
            text(12, 'next_caption', 11, 'widget_muted', bold=True, letterSpacing='0.08', textAllCaps='true'),
            text(12, 'next_name', 28, 'widget_fg', bold=True, layout_marginTop='3dp', fontFamily=GROTESK),
            next_prayer(12, 13, 15, 'widget_fg'),
        ], w='0dp', layout_weight='1'),
        col(8, [
            text(12, 'current_label', 12, 'widget_on_accent', bold=True, background='@drawable/widget_pill',
                 paddingStart='10dp', paddingEnd='10dp', paddingTop='4dp', paddingBottom='4dp'),
            clock(12, 'date', 'EEE, d MMM', 12, 'widget_muted', bold=False, layout_marginTop='8dp'),
            place_line(12),
        ], gravity='end'),
    ]),
    view('ProgressBar', 4, ['style="?android:attr/progressBarStyleHorizontal"'] + A(
        id='@+id/progress', layout_width='match_parent', layout_height='6dp', layout_marginTop='10dp',
        max='1000', progress='0', progressDrawable='@drawable/widget_progress')),
    prayers(4, 11, 15, top='10dp'),
], pad_t=14, pad_b=10, comment='Prayer: the next prayer, progress through the current one, and all five.')
write('layout/widget_prayer.xml', prayer)

# ---------------------------------------------------------------- Agenda
# Big date, weather and next prayer, then a roomy events list.
agenda = root([
    row(4, [
        row(8, [
            clock(12, 'day_number', 'd', 44, 'widget_accent_text', font=GROTESK),
            col(12, [
                clock(16, 'date', 'EEEE', 15, 'widget_fg'),
                clock(16, 'month', 'MMMM yyyy', 12, 'widget_muted', bold=False, layout_marginTop='2dp'),
            ], layout_marginStart='10dp'),
        ], w='0dp', id='@+id/area_clock', layout_weight='1', gravity='center_vertical'),
        col(8, [
            temp_block(12, 22, icon=20),
            next_prayer(12, 11, 12),
        ], id='@+id/area_weather', gravity='end'),
    ], gravity='center_vertical'),
    view('FrameLayout', 4, A(layout_width='match_parent', layout_height='1dp', layout_marginTop='10dp',
                             background='@color/widget_line')),
    events_list(4, header=False),
], pad_t=12, pad_b=8, gravity='top', comment="Agenda: today's events first; the list scrolls.")
write('layout/widget_agenda.xml', agenda)

# ---------------------------------------------------------------- Forecast
# Now and the next hours, with the next prayer at the foot.
hours = []
for i in range(6):
    hours.append(col(8, [
        text(12, f'hour_time_{i}', 11, 'widget_muted'),
        image(12, f'hour_icon_{i}', 'ic_w_cloud', 22, layout_marginTop='4dp'),
        text(12, f'hour_temp_{i}', 14, 'widget_fg', bold=True, layout_marginTop='4dp'),
    ], w='0dp', id=f'@+id/hour_{i}', layout_weight='1', gravity='center_horizontal'))
forecast = root([
    row(4, [
        col(8, [
            place_line(12, 'widget_muted', 12),
            temp_block(12, 34, icon=28),
            text(12, 'weather_desc', 12, 'widget_muted', layout_marginTop='3dp', ellipsize='end'),
        ], w='0dp', layout_weight='1'),
        col(8, [
            row(12, [
                clock(16, 'time', 'h:mm', 15, 'widget_fg', font=GROTESK),
                text(16, 'ampm', 11, 'widget_muted', bold=True, layout_marginStart='3dp'),
            ], w='wrap_content', baselineAligned='true'),
            clock(12, 'date', 'EEE, d MMM', 12, 'widget_muted', bold=False, layout_marginTop='3dp'),
            text(12, 'hilo', 12, 'widget_fg', bold=True, layout_marginTop='3dp'),
        ], id='@+id/area_clock', gravity='end'),
    ]),
    row(4, hours, id='@+id/area_hours', layout_marginTop='10dp'),
    row(4, [next_prayer(8, 12, 13)], id='@+id/area_prayers', layout_marginTop='8dp', gravity='center_horizontal'),
], pad_t=12, pad_b=10, comment='Forecast: the weather now and over the next hours.')
write('layout/widget_forecast.xml', forecast)

# ---------------------------------------------------------------- Square
# A small poster on the sunrise gradient.
square = root([
    col(4, [
        time_block(8, 30, 13, 'poster_fg', 'poster_muted'),
        clock(8, 'date', 'EEE, d MMM', 13, 'poster_fg', layout_marginTop='3dp'),
    ], w='match_parent', id='@+id/area_clock'),
    col(4, [
        row(8, [
            image(12, 'weather_icon', 'ic_w_cloud', 18),
            text(12, 'temp', 16, 'poster_fg', bold=True, layout_marginStart='5dp'),
        ], w='wrap_content', gravity='center_vertical'),
        text(8, 'feels_short', 11, 'poster_muted', layout_marginTop='3dp'),
    ], w='match_parent', id='@+id/area_weather', layout_marginTop='8dp'),
    view('FrameLayout', 4, A(layout_width='match_parent', layout_height='0dp', layout_weight='1')),
    row(4, [
        text(8, 'next_label', 12, 'widget_on_accent', bold=True),
        view('Chronometer', 8, A(id='@+id/next_timer', layout_width='wrap_content', layout_height='wrap_content',
                                 layout_marginStart='4dp', fontFamily=INTER, textColor='@color/widget_on_accent', textSize='12sp',
                                 textStyle='bold', visibility='gone')),
    ], id='@+id/area_prayers', background='@drawable/widget_pill_solid', gravity='center',
        paddingTop='6dp', paddingBottom='6dp'),
], bg='widget_bg_sunrise', pad_h=14, pad_t=14, pad_b=12, gravity='top', comment='Square: a 2x2 poster.')
write('layout/widget_square.xml', square)

# ---------------------------------------------------------------- Rows
write('layout/widget_day_header.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<!-- A day's heading in the events list: Today, Tomorrow, Sat 19 Dec. -->
<LinearLayout {NS}
    android:id="@+id/day_row"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:orientation="vertical"
    android:paddingTop="9dp"
    android:paddingBottom="1dp">
    <TextView
        android:id="@+id/day_label"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:includeFontPadding="false"
        android:fontFamily="@font/inter"
        android:textColor="@color/widget_fg"
        android:textSize="12sp"
        android:textStyle="bold"
        android:maxLines="1" />
</LinearLayout>
''')

write('layout/widget_event_row.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<!-- One event in the Classic widget, as on the Home tab: a dot, the title and when. -->
<LinearLayout {NS}
    android:id="@+id/event_row"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:orientation="horizontal"
    android:paddingTop="6dp"
    android:paddingBottom="2dp">
    <ImageView
        android:id="@+id/event_dot"
        android:layout_width="9dp"
        android:layout_height="9dp"
        android:layout_marginTop="4dp"
        android:src="@drawable/widget_dot"
        android:importantForAccessibility="no" />
    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_weight="1"
        android:layout_marginStart="11dp"
        android:orientation="vertical">
        <TextView
            android:id="@+id/event_title"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:includeFontPadding="false"
            android:fontFamily="@font/inter"
            android:textColor="@color/widget_fg"
            android:textSize="14sp"
            android:textStyle="bold"
            android:maxLines="1"
            android:ellipsize="end" />
        <TextView
            android:id="@+id/event_time"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginTop="3dp"
            android:includeFontPadding="false"
            android:fontFamily="@font/inter"
            android:textColor="@color/widget_muted"
            android:textSize="12sp"
            android:maxLines="1"
            android:ellipsize="end" />
    </LinearLayout>
</LinearLayout>
''')

write('layout/widget_agenda_row.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<!-- One event in the Agenda widget: a colour bar, the title and its times. -->
<LinearLayout {NS}
    android:id="@+id/event_row"
    android:layout_width="match_parent"
    android:layout_height="wrap_content"
    android:gravity="center_vertical"
    android:orientation="horizontal"
    android:paddingTop="7dp"
    android:paddingBottom="1dp">
    <ImageView
        android:id="@+id/event_dot"
        android:layout_width="4dp"
        android:layout_height="32dp"
        android:src="@drawable/widget_bar"
        android:importantForAccessibility="no" />
    <LinearLayout
        android:layout_width="0dp"
        android:layout_height="wrap_content"
        android:layout_weight="1"
        android:layout_marginStart="10dp"
        android:orientation="vertical">
        <TextView
            android:id="@+id/event_title"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:includeFontPadding="false"
            android:fontFamily="@font/inter"
            android:textColor="@color/widget_fg"
            android:textSize="14sp"
            android:textStyle="bold"
            android:maxLines="1"
            android:ellipsize="end" />
        <TextView
            android:id="@+id/event_time"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginTop="3dp"
            android:includeFontPadding="false"
            android:fontFamily="@font/inter"
            android:textColor="@color/widget_muted"
            android:textSize="12sp"
            android:maxLines="1" />
    </LinearLayout>
</LinearLayout>
''')

# ---------------------------------------------------------------- Drawables
write('drawable/ic_chevron.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24"
    android:tint="@color/widget_muted">
    <path android:fillColor="#FFFFFFFF" android:pathData="M8.59,16.59L13.17,12 8.59,7.41 10,6l6,6 -6,6z" />
</vector>
''')
write('font/inter.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<!-- Inter, as in the app. Bold text uses the semibold cut, as the app does. -->
<font-family xmlns:android="http://schemas.android.com/apk/res/android">
    <font android:font="@font/inter_regular" android:fontStyle="normal" android:fontWeight="400" />
    <font android:font="@font/inter_semibold" android:fontStyle="normal" android:fontWeight="700" />
</font-family>
''')
write('font/space_grotesk.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<!-- Space Grotesk Bold, the app's heading font, for large numbers. -->
<font-family xmlns:android="http://schemas.android.com/apk/res/android">
    <font android:font="@font/space_grotesk_bold" android:fontStyle="normal" android:fontWeight="400" />
    <font android:font="@font/space_grotesk_bold" android:fontStyle="normal" android:fontWeight="700" />
</font-family>
''')
# Classic's background follows the phone: on Android 12+ it takes the
# wallpaper's colours (Material You), light or dark with the system; older
# versions use My Day's navy or white. The opacity is a setting in the app.
write('drawable/widget_bg_classic.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/widget_classic_bg" />
    <corners android:radius="24dp" />
</shape>
''')
for folder, bg, bg_alpha, line in [
    ('color', '@color/widget_bg', '1', '@color/widget_line'),
    ('color-night', '@color/widget_bg', '1', '@color/widget_line'),
    ('color-v31', '@android:color/system_neutral2_10', '1', '@android:color/system_neutral2_100'),
    ('color-night-v31', '@android:color/system_neutral2_900', '1', '@android:color/system_neutral2_700'),
]:
    write(f'{folder}/widget_classic_bg.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<selector xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:alpha="{bg_alpha}" android:color="{bg}" />
</selector>
''')
    write(f'{folder}/widget_classic_line.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<selector xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:color="{line}" />
</selector>
''')

write('drawable/widget_bg_glass.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="@color/widget_glass" />
    <corners android:radius="22dp" />
</shape>
''')
write('drawable/widget_bg_sunrise.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<!-- Night sky at the top, warming to sunrise at the bottom. -->
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="270" android:startColor="#FF16213E" android:centerColor="#FF3B3557" android:endColor="#FFB8691A" android:type="linear" />
    <corners android:radius="24dp" />
</shape>
''')
write('drawable/widget_pill_solid.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#FFF5A524" />
    <corners android:radius="12dp" />
</shape>
''')
write('drawable/widget_bar.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#FFFFFFFF" />
    <corners android:radius="2dp" />
</shape>
''')
write('drawable/widget_progress.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:id="@android:id/background">
        <shape android:shape="rectangle">
            <solid android:color="@color/widget_line" />
            <corners android:radius="3dp" />
        </shape>
    </item>
    <item android:id="@android:id/progress">
        <clip>
            <shape android:shape="rectangle">
                <solid android:color="@color/widget_accent" />
                <corners android:radius="3dp" />
            </shape>
        </clip>
    </item>
</layer-list>
''')

# ---------------------------------------------------------------- Provider info
STYLES = [
    # name, layout, cells w x h, min w/h dp, resize, description
    ('widget_info', 'widget_main', 4, 3, 250, 160, 'widget_desc_classic', 520),
    ('widget_glance_info', 'widget_glance', 4, 1, 250, 50, 'widget_desc_glance', 120),
    ('widget_prayer_info', 'widget_prayer', 4, 2, 250, 110, 'widget_desc_prayer', 220),
    ('widget_agenda_info', 'widget_agenda', 4, 3, 250, 180, 'widget_desc_agenda', 500),
    ('widget_forecast_info', 'widget_forecast', 4, 2, 250, 140, 'widget_desc_forecast', 260),
    ('widget_square_info', 'widget_square', 2, 2, 110, 110, 'widget_desc_square', 220),
    ('widget_top_info', 'widget_top', 4, 1, 250, 50, 'widget_desc_top', 200),
    ('widget_plan_info', 'widget_plan', 4, 2, 250, 120, 'widget_desc_plan', 480),
]
for name, layout, cw, ch, mw, mh, desc, maxh in STYLES:
    write(f'xml/{name}.xml', f'''
<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:minWidth="{mw}dp"
    android:minHeight="{mh}dp"
    android:targetCellWidth="{cw}"
    android:targetCellHeight="{ch}"
    android:minResizeWidth="{min(mw, 180)}dp"
    android:minResizeHeight="{mh}dp"
    android:maxResizeHeight="{maxh}dp"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="1800000"
    android:initialLayout="@layout/{layout}"
    android:previewLayout="@layout/{layout}"
    android:description="@string/{desc}"
    android:widgetCategory="home_screen" />
''')

write('values/widget_strings.xml', '''
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="widget_description">Time, weather, prayer times and today\\'s events</string>
    <string name="widget_name_classic">My Day</string>
    <string name="widget_name_glance">My Day · Glance</string>
    <string name="widget_name_prayer">My Day · Prayer</string>
    <string name="widget_name_agenda">My Day · Agenda</string>
    <string name="widget_name_forecast">My Day · Forecast</string>
    <string name="widget_name_square">My Day · Square</string>
    <string name="widget_name_top">My Day · Time &amp; weather</string>
    <string name="widget_name_plan">My Day · Prayers &amp; events</string>
    <string name="widget_desc_classic">Everything at once: time, weather, prayers and today\\'s events</string>
    <string name="widget_desc_glance">A slim band: time, date, next prayer and temperature</string>
    <string name="widget_desc_prayer">The next prayer, large, with all five times</string>
    <string name="widget_desc_agenda">Today\\'s events, with the date and weather</string>
    <string name="widget_desc_forecast">The weather now and over the next hours</string>
    <string name="widget_desc_square">A small square: time, temperature and next prayer</string>
    <string name="widget_desc_top">Classic\\'s top: the time and date with the weather</string>
    <string name="widget_desc_plan">Classic\\'s lower half: prayer times and the week\\'s events</string>
</resources>
''')
# ---------------------------------------------------------------- Background colour
# With a background colour chosen in the app, the renderer tints the
# background and switches to one of these copies of each layout: light text
# for dark colours (_ondark), dark text for light ones (_onlight). The normal
# layouts follow the phone's light or dark mode instead.
TONES = {
    'ondark': dict(fg='#FFFFF4E0', muted='#B3FFFFFF', line='#33FFFFFF', accent_text='#FFF5A524'),
    'onlight': dict(fg='#FF16213E', muted='#A616213E', line='#2616213E', accent_text='#FFA45F00'),
}
TONED = {  # colour in the normal layouts -> colour in the copies
    'widget_fg': 'fg', 'poster_fg': 'fg',
    'widget_muted': 'muted', 'poster_muted': 'muted',
    'widget_line': 'line', 'widget_classic_line': 'line',
    'widget_accent_text': 'accent_text',
}
TINTED = ['ic_chevron', 'ic_place']  # drawables drawn in widget_muted
LAYOUTS = ['widget_main', 'widget_glance', 'widget_prayer', 'widget_agenda', 'widget_forecast', 'widget_square',
           'widget_top', 'widget_plan', 'widget_event_row', 'widget_agenda_row', 'widget_day_header']
write('values/widget_tone_colors.xml', '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n' + ''.join(
    f'    <color name="widget_{k}_{tone}">{v}</color>\n' for tone, c in TONES.items() for k, v in c.items()
) + '</resources>\n')
for name in LAYOUTS:
    with open(os.path.join(RES, f'layout/{name}.xml')) as f:
        base = f.read()
    for tone in TONES:
        out = base
        for colour, key in TONED.items():
            out = out.replace(f'@color/{colour}"', f'@color/widget_{key}_{tone}"')
        for d in TINTED:
            out = out.replace(f'android:src="@drawable/{d}"',
                              f'android:src="@drawable/{d}"\n{" " * 0}    android:tint="@color/widget_muted_{tone}"')
        write(f'layout/{name}_{tone}.xml', out)

print('ok')
