Class {
	#name : #GtRrCheckSchedulingExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrCheckSchedulingExamples >> classSideExampleTimeIsFoundByItsStringName [
	"The class name of a class-side check is a String ('Foo class', as GtExample>>#providerClass name answers); the times keep class names as Symbols.
	The times only record selectors the class understands, so the check here is a class-side method of GtRrCheckSchedulingTimes"

	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| schedulingTimes |
	schedulingTimes := self emptyTimes.
	schedulingTimes
		atClassName: 'GtRrCheckSchedulingTimes class'
		selector: #uniqueInstance
		add: 3 seconds
		endTime: DateAndTime now.
	self assert: (schedulingTimes times keys allSatisfy: #isSymbol).
	self
		assert: (schedulingTimes timeForClassName: 'GtRrCheckSchedulingTimes class' selector: #uniqueInstance)
		equals: 3 seconds.
	self
		assert: (schedulingTimes atClassName: 'GtRrCheckSchedulingTimes class') == (schedulingTimes atClassName: #'GtRrCheckSchedulingTimes class').
	^ schedulingTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> emptySchedulingTimesWhenNeitherFileCanBeLoaded [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file loadedTimes |
	file := FileSystem memory / 'scheduling.times.json'.
	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self assert: loadedTimes class equals: GtRrCheckSchedulingTimes.
	self assert: loadedTimes times isEmpty.
	self
		deny: loadedTimes
		identicalTo: (GtRrCheckSchedulingTimes loadFromFileWithFallback: file).
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> emptyTimes [
	"Answer an empty {{gtClass:GtRrTestSchedulingTimes}} object, confirming that it falls back to the the unknownDurationValue.
	This example assumes {{gtClass:GtRrSampleExample}} exists."

	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| testSchedulingTimes |
	testSchedulingTimes := GtRrCheckSchedulingTimes new.
	testSchedulingTimes timeStrategy: GtRrCheckSchedulingTimeLatestStrategy new.
	self assert: testSchedulingTimes times isEmpty.
	self
		assert: testSchedulingTimes unknownDuration defaultValue
		equals: GtRrCheckScheduler defaultTaskDuration.

	^ testSchedulingTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> missingSchedulingTimesFileWithBackup [
	<gtExample>
	<return: #FileReference>
	| file |
	file := FileSystem memory / 'scheduling.times.json'.
	self classSideExampleTimeIsFoundByItsStringName
		saveToFile: file parent / 'scheduling.times.bak'.
	self deny: file exists.
	^ file
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> savingAfterRecoveringFromDirectoryPreservesBackup [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file backup backupContents loadedTimes |
	file := self missingSchedulingTimesFileWithBackup.
	file ensureCreateDirectory.
	backup := file withExtension: 'bak'.
	backupContents := backup contents.

	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self
		assert: (loadedTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	self assert: file isDirectory.

	self should: [ self emptyTimes saveToFile: file ] raise: Error.
	self assert: file isDirectory.
	self assert: backup contents equals: backupContents.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> savingAfterRecoveryPreservesBackup [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file backedUpTimes |
	file := self missingSchedulingTimesFileWithBackup.
	file writeStreamDo: [ :stream | stream nextPutAll: '{' ].
	GtRrCheckSchedulingTimes loadFromFileWithFallback: file.

	self emptyTimes saveToFile: file.

	self assert: (GtRrCheckSchedulingTimes loadFromFile: file) times isEmpty.
	backedUpTimes := GtRrCheckSchedulingTimes
			loadFromFile: (file withExtension: 'bak').
	self
		assert: (backedUpTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	^ backedUpTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> savingWithCorruptPrimaryPreservesBackup [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file backup backupContents loadedTimes |
	file := self missingSchedulingTimesFileWithBackup.
	file writeStreamDo: [ :stream | stream nextPutAll: '{' ].
	backup := file withExtension: 'bak'.
	backupContents := backup contents.

	self emptyTimes saveToFile: file.

	loadedTimes := GtRrCheckSchedulingTimes loadFromFile: file.
	self assert: loadedTimes times isEmpty.
	self assert: backup contents equals: backupContents.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> scheduleSampleExamples [
	<gtExample>
	<return: #OrderedCollection>
	| schedulingTimes scheduler tasks |
	schedulingTimes := self emptyTimes.
	schedulingTimes
		atClassName: #GtRrSampleExample
			selector: #passExample
			add: 20 seconds
			endTime: DateAndTime now;
		atClassName: #GtRrSampleExample
			selector: #failExample
			add: 1 second
			endTime: DateAndTime now;
		atClassName: #GtRrSampleExample
			selector: #errorExample
			add: 2 seconds
			endTime: DateAndTime now.

	scheduler := GtRrCheckScheduler new schedulingTimes: schedulingTimes.

	tasks := scheduler
			allocateTasks: {GtRrClassExampleTask exampleClassName: #GtRrSampleExample}.

	self assert: tasks size equals: 4.
	tasks do: [ :task | self assert: task checkNames size equals: 1 ].

	^ tasks
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> schedulingTimesLoadedFromBackupWhenPrimaryHasWrongType [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file loadedTimes |
	file := self missingSchedulingTimesFileWithBackup.
	file writeStreamDo: [ :stream | stream nextPutAll: '{}' ].
	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self
		assert: (loadedTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	self deny: file exists.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> schedulingTimesLoadedFromBackupWhenPrimaryIsCorrupt [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file loadedTimes |
	file := self missingSchedulingTimesFileWithBackup.
	file writeStreamDo: [ :stream | stream nextPutAll: '{' ].
	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self
		assert: (loadedTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	self deny: file exists.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> schedulingTimesLoadedFromBackupWhenPrimaryIsMissing [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file loadedTimes |
	file := self missingSchedulingTimesFileWithBackup.
	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self
		assert: (loadedTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> schedulingTimesLoadedFromPrimary [
	<gtExample>
	<return: #GtRrCheckSchedulingTimes>
	| file loadedTimes |
	file := FileSystem memory / 'scheduling.times.json'.
	self emptyTimes saveToFile: file.
	self classSideExampleTimeIsFoundByItsStringName saveToFile: file.
	self assert: (file withExtension: 'bak') exists.

	loadedTimes := GtRrCheckSchedulingTimes loadFromFileWithFallback: file.
	self
		assert: (loadedTimes
				timeForClassName: 'GtRrCheckSchedulingTimes class'
				selector: #uniqueInstance)
		equals: 3 seconds.
	self assert: file exists.
	^ loadedTimes
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> timesUpdatedFromExampleJob [
	"Demonstrate updating the persistent times from a {{gtClass:GtRrTasksJob}}"

	<gtExample>
	<return: #GtRrCheckSchedulingExamples>
	| persistentTimes task job initialTime newTime testCaseAnnouncement |
	persistentTimes := self emptyTimes.
	initialTime := persistentTimes
			timeForClassName: #GtRrSampleExample
			selector: #passExample.
	self assert: initialTime equals: GtRrCheckScheduler defaultTaskDuration.

	task := GtRrExplicitExampleTask
			exampleNames: {#GtRrSampleExample -> #passExample}.
	job := GtRrChecksJob tasks: {task}.
	persistentTimes onJobStarted: (GtRrJobStartedAnnouncement job: job).
	job runInImage.
	testCaseAnnouncement := job results first result first.
	newTime := testCaseAnnouncement duration.
	self deny: newTime equals: initialTime.
	self
		assert: (persistentTimes timeForClassName: #GtRrSampleExample selector: #passExample)
		equals: newTime
]

{ #category : #examples }
GtRrCheckSchedulingExamples >> timesUpdatedFromSUnitJob [
	"Demonstrate updating the persistent times from a {{gtClass:GtRrTasksJob}}"

	<gtExample>
	<return: #GtRrCheckSchedulingExamples>
	| persistentTimes task job initialTime newTime testCaseAnnouncement |
	persistentTimes := self emptyTimes.
	initialTime := persistentTimes
			timeForClassName: #GtRrSampleTest
			selector: #testPass.
	self assert: initialTime equals: GtRrCheckScheduler defaultTaskDuration.

	task := GtRrExplicitSUnitTask sunitTestNames: {#GtRrSampleTest -> #testPass}.
	job := GtRrChecksJob tasks: {task}.
	persistentTimes onJobStarted: (GtRrJobStartedAnnouncement job: job).
	job runInImage.
	testCaseAnnouncement := job results first result first.
	newTime := testCaseAnnouncement duration.
	self deny: newTime equals: initialTime.
	self
		assert: (persistentTimes timeForClassName: #GtRrSampleTest selector: #testPass)
		equals: newTime
]
