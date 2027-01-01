typedef Json = Map<String, dynamic>;

enum Role { hrd, employee }

class Problem implements Exception {
  final String message;
  const Problem(this.message);
  @override
  String toString() => message;
}

void require(bool ok, String hint) {
  if (!ok) throw Problem(hint);
}

class Session {
  const Session({
    required this.id,
    required this.role,
    required this.access,
    required this.refresh,
  });
  final String id;
  final String role;
  final String access;
  final String refresh;
  factory Session.fromJson(Json j) => Session(
    id: j['id'] as String,
    role: j['role'] as String,
    access: j['access'] as String,
    refresh: j['refresh'] as String,
  );
  Json toJson() => {
    'id': id,
    'role': role,
    'access': access,
    'refresh': refresh,
  };
  bool get hrd => role == Role.hrd.name;
}

class Employee {
  const Employee({
    required this.id,
    required this.name,
    required this.nik,
    required this.email,
    required this.phone,
    required this.department,
    required this.title,
    required this.shift,
    required this.joined,
    required this.active,
    required this.salary,
    required this.allowance,
    required this.overtimeRate,
    required this.lateFine,
    required this.absentFine,
    required this.bpjs,
    required this.tax,
  });
  final String id;
  final String name;
  final String nik;
  final String email;
  final String phone;
  final String department;
  final String title;
  final String shift;
  final String joined;
  final bool active;
  final int salary;
  final int allowance;
  final int overtimeRate;
  final int lateFine;
  final int absentFine;
  final int bpjs;
  final int tax;
  factory Employee.fromJson(Json j) => Employee(
    id: j['id'] as String,
    name: j['name'] as String,
    nik: j['nik'] as String,
    email: j['email'] as String,
    phone: j['phone'] as String,
    department: j['department'] as String,
    title: j['title'] as String,
    shift: j['shift'] as String,
    joined: j['joined'] as String,
    active: j['active'] as bool,
    salary: j['salary'] as int,
    allowance: j['allowance'] as int,
    overtimeRate: j['overtimeRate'] as int,
    lateFine: j['lateFine'] as int,
    absentFine: j['absentFine'] as int,
    bpjs: j['bpjs'] as int,
    tax: j['tax'] as int,
  );
  Json toJson() => {
    'id': id,
    'name': name,
    'nik': nik,
    'email': email,
    'phone': phone,
    'department': department,
    'title': title,
    'shift': shift,
    'joined': joined,
    'active': active,
    'salary': salary,
    'allowance': allowance,
    'overtimeRate': overtimeRate,
    'lateFine': lateFine,
    'absentFine': absentFine,
    'bpjs': bpjs,
    'tax': tax,
  };
}

class Shift {
  const Shift({
    required this.id,
    required this.name,
    required this.start,
    required this.end,
    required this.grace,
  });
  final String id;
  final String name;
  final int start;
  final int end;
  final int grace;
  factory Shift.fromJson(Json j) => Shift(
    id: j['id'] as String,
    name: j['name'] as String,
    start: j['start'] as int,
    end: j['end'] as int,
    grace: j['grace'] as int,
  );
  Json toJson() => {
    'id': id,
    'name': name,
    'start': start,
    'end': end,
    'grace': grace,
  };
}

class Roster {
  const Roster({
    required this.employee,
    required this.date,
    required this.shift,
  });
  final String employee;
  final String date;
  final String shift;
  factory Roster.fromJson(Json j) => Roster(
    employee: j['employee'] as String,
    date: j['date'] as String,
    shift: j['shift'] as String,
  );
  Json toJson() => {'employee': employee, 'date': date, 'shift': shift};
}

class Attendance {
  const Attendance({
    required this.employee,
    required this.date,
    required this.shift,
    required this.name,
    required this.inAt,
    required this.outAt,
    required this.inFile,
    required this.outFile,
    required this.late,
    required this.early,
    required this.overtime,
    required this.start,
    required this.end,
    required this.grace,
  });
  final String employee;
  final String date;
  final String shift;
  final String name;
  final String inAt;
  final String outAt;
  final String inFile;
  final String outFile;
  final int late;
  final int early;
  final int overtime;
  final int start;
  final int end;
  final int grace;
  factory Attendance.fromJson(Json j) => Attendance(
    employee: j['employee'] as String,
    date: j['date'] as String,
    shift: j['shift'] as String,
    name: j['name'] as String,
    inAt: j['inAt'] as String,
    outAt: j['outAt'] as String,
    inFile: j['inFile'] as String,
    outFile: j['outFile'] as String,
    late: j['late'] as int,
    early: j['early'] as int,
    overtime: j['overtime'] as int,
    start: j['start'] as int,
    end: j['end'] as int,
    grace: j['grace'] as int,
  );
  Json toJson() => {
    'employee': employee,
    'date': date,
    'shift': shift,
    'name': name,
    'inAt': inAt,
    'outAt': outAt,
    'inFile': inFile,
    'outFile': outFile,
    'late': late,
    'early': early,
    'overtime': overtime,
    'start': start,
    'end': end,
    'grace': grace,
  };
  bool get open => outAt.isEmpty;
}

class Sick {
  const Sick({
    required this.id,
    required this.employee,
    required this.start,
    required this.end,
    required this.reason,
    required this.file,
    required this.state,
    required this.note,
    required this.created,
  });
  final String id;
  final String employee;
  final String start;
  final String end;
  final String reason;
  final String file;
  final String state;
  final String note;
  final String created;
  factory Sick.fromJson(Json j) => Sick(
    id: j['id'] as String,
    employee: j['employee'] as String,
    start: j['start'] as String,
    end: j['end'] as String,
    reason: j['reason'] as String,
    file: j['file'] as String,
    state: j['state'] as String,
    note: j['note'] as String,
    created: j['created'] as String,
  );
  Json toJson() => {
    'id': id,
    'employee': employee,
    'start': start,
    'end': end,
    'reason': reason,
    'file': file,
    'state': state,
    'note': note,
    'created': created,
  };
}

class Notice {
  const Notice({
    required this.id,
    required this.title,
    required this.category,
    required this.body,
    required this.start,
    required this.end,
    required this.file,
    required this.created,
    required this.readers,
  });
  final String id;
  final String title;
  final String category;
  final String body;
  final String start;
  final String end;
  final String file;
  final String created;
  final List<String> readers;
  factory Notice.fromJson(Json j) => Notice(
    id: j['id'] as String,
    title: j['title'] as String,
    category: j['category'] as String,
    body: j['body'] as String,
    start: j['start'] as String,
    end: j['end'] as String,
    file: j['file'] as String,
    created: j['created'] as String,
    readers: List<String>.from(j['readers'] as List),
  );
  Json toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'body': body,
    'start': start,
    'end': end,
    'file': file,
    'created': created,
    'readers': readers,
  };
}

class Slip {
  const Slip({
    required this.id,
    required this.employee,
    required this.period,
    required this.name,
    required this.nik,
    required this.department,
    required this.shift,
    required this.issued,
    required this.salary,
    required this.allowance,
    required this.overtimePay,
    required this.bpjs,
    required this.tax,
    required this.lateFee,
    required this.absentFee,
    required this.bonus,
    required this.deduction,
    required this.attended,
    required this.absent,
    required this.sick,
    required this.lateCount,
    required this.lateMinutes,
    required this.overtimeMinutes,
  });
  final String id;
  final String employee;
  final String period;
  final String name;
  final String nik;
  final String department;
  final String shift;
  final String issued;
  final int salary;
  final int allowance;
  final int overtimePay;
  final int bpjs;
  final int tax;
  final int lateFee;
  final int absentFee;
  final int bonus;
  final int deduction;
  final int attended;
  final int absent;
  final int sick;
  final int lateCount;
  final int lateMinutes;
  final int overtimeMinutes;
  factory Slip.fromJson(Json j) => Slip(
    id: j['id'] as String,
    employee: j['employee'] as String,
    period: j['period'] as String,
    name: j['name'] as String,
    nik: j['nik'] as String,
    department: j['department'] as String,
    shift: j['shift'] as String,
    issued: j['issued'] as String,
    salary: j['salary'] as int,
    allowance: j['allowance'] as int,
    overtimePay: j['overtimePay'] as int,
    bpjs: j['bpjs'] as int,
    tax: j['tax'] as int,
    lateFee: j['lateFee'] as int,
    absentFee: j['absentFee'] as int,
    bonus: j['bonus'] as int,
    deduction: j['deduction'] as int,
    attended: j['attended'] as int,
    absent: j['absent'] as int,
    sick: j['sick'] as int,
    lateCount: j['lateCount'] as int,
    lateMinutes: j['lateMinutes'] as int,
    overtimeMinutes: j['overtimeMinutes'] as int,
  );
  Json toJson() => {
    'id': id,
    'employee': employee,
    'period': period,
    'name': name,
    'nik': nik,
    'department': department,
    'shift': shift,
    'issued': issued,
    'salary': salary,
    'allowance': allowance,
    'overtimePay': overtimePay,
    'bpjs': bpjs,
    'tax': tax,
    'lateFee': lateFee,
    'absentFee': absentFee,
    'bonus': bonus,
    'deduction': deduction,
    'attended': attended,
    'absent': absent,
    'sick': sick,
    'lateCount': lateCount,
    'lateMinutes': lateMinutes,
    'overtimeMinutes': overtimeMinutes,
  };
  int get gross => salary + allowance + overtimePay + bonus;
  int get discounts => bpjs + tax + lateFee + absentFee + deduction;
  int get net => gross - discounts;
}

class Office {
  const Office({
    required this.latitude,
    required this.longitude,
    required this.radius,
  });
  final double latitude;
  final double longitude;
  final double radius;
  factory Office.fromJson(Json j) => Office(
    latitude: (j['latitude'] as num).toDouble(),
    longitude: (j['longitude'] as num).toDouble(),
    radius: (j['radius'] as num).toDouble(),
  );
  Json toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'radius': radius,
  };
}

class Workspace {
  Workspace({
    this.name = '',
    this.kpis = const [],
    required this.office,
    required this.employees,
    required this.shifts,
    required this.roster,
    required this.attendance,
    required this.sick,
    required this.notices,
    required this.slips,
  });
  final String name;
  final List<Json> kpis;
  final Office office;
  final List<Employee> employees;
  final List<Shift> shifts;
  final List<Roster> roster;
  final List<Attendance> attendance;
  final List<Sick> sick;
  final List<Notice> notices;
  final List<Slip> slips;
  factory Workspace.fromJson(Json j) => Workspace(
    name: j['name'] ?? '',
    kpis: List<Json>.from(j['kpis'] ?? []),
    office: Office.fromJson(j['office']),
    employees: (j['employees'] as List)
        .map((a) => Employee.fromJson(a as Json))
        .toList(),
    shifts: (j['shifts'] as List)
        .map((a) => Shift.fromJson(a as Json))
        .toList(),
    roster: (j['roster'] as List)
        .map((a) => Roster.fromJson(a as Json))
        .toList(),
    attendance: (j['attendance'] as List)
        .map((a) => Attendance.fromJson(a as Json))
        .toList(),
    sick: (j['sick'] as List).map((a) => Sick.fromJson(a as Json)).toList(),
    notices: (j['notices'] as List)
        .map((a) => Notice.fromJson(a as Json))
        .toList(),
    slips: (j['slips'] as List).map((a) => Slip.fromJson(a as Json)).toList(),
  );
  Json toJson() => {
    'name': name,
    'kpis': kpis,
    'office': office.toJson(),
    'employees': employees.map((a) => a.toJson()).toList(),
    'shifts': shifts.map((a) => a.toJson()).toList(),
    'roster': roster.map((a) => a.toJson()).toList(),
    'attendance': attendance.map((a) => a.toJson()).toList(),
    'sick': sick.map((a) => a.toJson()).toList(),
    'notices': notices.map((a) => a.toJson()).toList(),
    'slips': slips.map((a) => a.toJson()).toList(),
  };
  late final people = {for (final e in employees) e.id: e};
  late final patterns = {for (final s in shifts) s.id: s};
  late final overrides = {
    for (final r in roster) '${r.employee}:${r.date}': r.shift,
  };
  late final punches = {
    for (final a in attendance) '${a.employee}:${a.date}': a,
  };
  late final approved = sick.where((s) => s.state == 'approved').toList();
  late final offDays = <String, Set<String>>{};
  Shift shiftFor(Employee e, String day) =>
      patterns[overrides['${e.id}:$day'] ?? e.shift]!;
  Attendance? punch(String id, String day) => punches['$id:$day'];
  bool onLeave(String id, String day) => offDays
      .putIfAbsent(id, () {
        final dates = <String>{};
        for (final l in approved.where((x) => x.employee == id)) {
          final until = DateTime.parse(l.end);
          for (
            var d = DateTime.parse(l.start);
            !d.isAfter(until);
            d = d.add(const Duration(days: 1))
          ) {
            dates.add(d.toIso8601String().substring(0, 10));
          }
        }
        return dates;
      })
      .contains(day);
  String who(String id) => people[id]?.name ?? 'Karyawan';
  Iterable<Employee> get active => employees.where((e) => e.active);
}
